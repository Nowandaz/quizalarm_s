-- Arena follow-up: show usernames when no display name is set, and let
-- squad chat messages be edited and replied to. Authors can edit or delete
-- their own messages; the squad owner and app admins can still delete any
-- message. All Arena tables keep RLS with no client policies; only the
-- service-role RPCs below are callable by the API server.

-- ---------------------------------------------------------------- names
-- Prefer the profile's display name, then the unique Arena username, then
-- the original 'Learner' fallback. This makes a username the visible name
-- for accounts that never entered a separate display name.
create or replace function public.arena_display_name(who uuid) returns text
language sql stable security definer set search_path = public as $$
  select coalesce(
    nullif(trim(display_name), ''),
    nullif(trim(username), ''),
    'Learner'
  )
  from public.profiles where id = who;
$$;

-- ------------------------------------------------------------ chat schema
alter table public.squad_messages
  add column if not exists edited_at timestamptz;
alter table public.squad_messages
  add column if not exists reply_to_id uuid;
alter table public.squad_messages
  drop constraint if exists squad_messages_reply_to_id_fkey;
alter table public.squad_messages
  add constraint squad_messages_reply_to_id_fkey
  foreign key (reply_to_id) references public.squad_messages (id)
  on delete set null;

-- Message JSON now includes edit/reply metadata and per-viewer abilities.
-- [can_delete] remains the moderator flag (squad owner or app admin); an
-- author may also edit or delete their own message.
create or replace function public.arena_squad_message_json(
  m public.squad_messages, viewer uuid, can_delete boolean
) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', m.id,
    'squad_id', m.squad_id,
    'user_id', m.user_id,
    'display_name', coalesce(public.arena_display_name(m.user_id), 'Learner'),
    'is_you', m.user_id = viewer,
    'body', m.body,
    'created_at', m.created_at,
    'edited_at', m.edited_at,
    'reply_to_id', m.reply_to_id,
    'reply_to', case when m.reply_to_id is null then null else (
      select jsonb_build_object(
        'id', r.id,
        'user_id', r.user_id,
        'display_name', coalesce(public.arena_display_name(r.user_id), 'Learner'),
        'body', r.body
      )
      from public.squad_messages r where r.id = m.reply_to_id
    ) end,
    'can_edit', m.user_id = viewer,
    'can_delete', can_delete or m.user_id = viewer
  );
$$;
revoke all on function public.arena_squad_message_json(public.squad_messages, uuid, boolean)
  from public, anon, authenticated;
grant execute on function public.arena_squad_message_json(public.squad_messages, uuid, boolean)
  to service_role;

-- Send gains an optional reply target in the same squad. Drop the old
-- 3-argument signature so PostgREST resolves one function with the default.
drop function if exists public.arena_send_squad_message(uuid, uuid, text);
create function public.arena_send_squad_message(
  actor uuid, squad_id uuid, body text, reply_to uuid default null
) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  target public.squads%rowtype;
  clean text := btrim(coalesce(body, ''));
  saved public.squad_messages%rowtype;
  can_delete boolean;
begin
  select * into target from public.squads where id = squad_id;
  if not found then
    raise exception 'No such squad.' using errcode = 'P0002';
  end if;
  if not exists (select 1 from public.squad_members
                 where public.squad_members.squad_id =
                     arena_send_squad_message.squad_id
                   and public.squad_members.user_id =
                     arena_send_squad_message.actor) then
    raise exception 'You are not in this squad.' using errcode = '42501';
  end if;
  if char_length(clean) < 1 then
    raise exception 'Type a message first.' using errcode = '23514';
  end if;
  if char_length(clean) > 1000 then
    raise exception 'Keep messages to 1000 characters.' using errcode = '23514';
  end if;
  if reply_to is not null and not exists (
    select 1 from public.squad_messages
    where id = reply_to
      and squad_id = arena_send_squad_message.squad_id
  ) then
    raise exception 'That message is no longer in this squad.' using errcode = 'P0002';
  end if;
  insert into public.squad_messages (squad_id, user_id, body, reply_to_id)
  values (arena_send_squad_message.squad_id,
          arena_send_squad_message.actor, clean, reply_to)
  returning * into saved;
  can_delete := target.owner_id = arena_send_squad_message.actor
    or exists (select 1 from public.profiles
               where id = arena_send_squad_message.actor and role = 'admin');
  return jsonb_build_object(
    'message', public.arena_squad_message_json(
      saved, arena_send_squad_message.actor, can_delete)
  );
end $$;
revoke all on function public.arena_send_squad_message(uuid, uuid, text, uuid)
  from public, anon, authenticated;
grant execute on function public.arena_send_squad_message(uuid, uuid, text, uuid)
  to service_role;

-- Authors edit their own plain-text messages.
create function public.arena_edit_squad_message(
  actor uuid, message_id uuid, new_body text
) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  saved public.squad_messages%rowtype;
  target public.squads%rowtype;
  clean text := btrim(coalesce(new_body, ''));
  can_delete boolean;
begin
  select * into saved from public.squad_messages where id = message_id for update;
  if not found then
    raise exception 'No such message.' using errcode = 'P0002';
  end if;
  if saved.user_id <> actor then
    raise exception 'Only the author can edit this message.' using errcode = '42501';
  end if;
  if char_length(clean) < 1 then
    raise exception 'Type a message first.' using errcode = '23514';
  end if;
  if char_length(clean) > 1000 then
    raise exception 'Keep messages to 1000 characters.' using errcode = '23514';
  end if;
  select * into target from public.squads where id = saved.squad_id;
  if not found then
    raise exception 'No such squad.' using errcode = 'P0002';
  end if;
  update public.squad_messages
    set body = clean, edited_at = now()
    where id = message_id
    returning * into saved;
  can_delete := target.owner_id = actor
    or exists (select 1 from public.profiles
               where id = actor and role = 'admin');
  return jsonb_build_object(
    'message', public.arena_squad_message_json(saved, actor, can_delete)
  );
end $$;
revoke all on function public.arena_edit_squad_message(uuid, uuid, text)
  from public, anon, authenticated;
grant execute on function public.arena_edit_squad_message(uuid, uuid, text)
  to service_role;

-- Authors, the squad owner or an app admin can delete a message.
create or replace function public.arena_delete_squad_message(
  actor uuid, message_id uuid
) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  saved public.squad_messages%rowtype;
  target public.squads%rowtype;
begin
  select * into saved from public.squad_messages where id = message_id for update;
  if not found then
    raise exception 'No such message.' using errcode = 'P0002';
  end if;
  select * into target from public.squads where id = saved.squad_id;
  if not found then
    raise exception 'No such squad.' using errcode = 'P0002';
  end if;
  if saved.user_id <> actor
     and target.owner_id <> actor
     and not exists (select 1 from public.profiles
                     where id = actor and role = 'admin') then
    raise exception 'Only the squad owner, an app admin or the author can delete messages.'
      using errcode = '42501';
  end if;
  delete from public.squad_messages where id = message_id;
  return jsonb_build_object('deleted', true, 'id', message_id, 'squad_id', saved.squad_id);
end $$;
revoke all on function public.arena_delete_squad_message(uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.arena_delete_squad_message(uuid, uuid)
  to service_role;
