-- Arena chat edit and reply (0032), plus username display fallback.
\set ON_ERROR_STOP on
begin;

create function pg_temp.expect(ok boolean, what text) returns void
language plpgsql as $$
begin
  if ok is not true then raise exception 'FAILED: %', what; end if;
  raise notice 'ok: %', what;
end $$;

create function pg_temp.refused(statement text, expected text, what text) returns void
language plpgsql as $$
begin
  begin
    execute statement;
  exception when others then
    if expected <> '' and position(lower(expected) in lower(sqlerrm)) = 0 then
      raise exception 'FAILED: % (unexpected error: %)', what, sqlerrm;
    end if;
    raise notice 'ok: %', what;
    return;
  end;
  raise exception 'FAILED: %', what;
end $$;
grant execute on all functions in schema pg_temp to service_role, authenticated;

insert into auth.users (id, email, raw_user_meta_data) values
  ('f0000000-0000-0000-0000-0000000000a1', 'ce-owner@x.test',
   '{"full_name":"Chat Owner","username":"chat_owner"}'),
  ('f0000000-0000-0000-0000-0000000000a2', 'ce-writer@x.test',
   '{"full_name":"","username":"writer_2"}'),
  ('f0000000-0000-0000-0000-0000000000a3', 'ce-outsider@x.test',
   '{"full_name":"","username":null}');

set role service_role;
select pg_temp.expect(
  public.arena_display_name('f0000000-0000-0000-0000-0000000000a2') = 'writer_2',
  'an empty display name falls back to the username');
reset role;
update public.profiles set username = null
  where id = 'f0000000-0000-0000-0000-0000000000a3';
set role service_role;
select pg_temp.expect(
  public.arena_display_name('f0000000-0000-0000-0000-0000000000a3') = 'Learner',
  'Learner remains the last fallback when both name fields are empty');

select public.arena_create_squad(
  'f0000000-0000-0000-0000-0000000000a1', 'Chat Coven', null,
  array['correct_answers']) as sq \gset
select (:'sq'::jsonb->'squad'->>'id') as sid,
       (:'sq'::jsonb->'squad'->>'invite_code') as scode \gset
select public.arena_join_squad(
  'f0000000-0000-0000-0000-0000000000a2', :'scode') as joined \gset

select public.arena_send_squad_message(
  'f0000000-0000-0000-0000-0000000000a2', :'sid'::uuid,
  'First draft') as sent \gset
select (:'sent'::jsonb->'message'->>'id') as mid \gset
select pg_temp.expect(
  (:'sent'::jsonb->'message'->>'display_name') = 'writer_2'
  and (:'sent'::jsonb->'message'->>'edited_at') is null
  and (:'sent'::jsonb->'message'->>'can_edit')::boolean is true
  and (:'sent'::jsonb->'message'->>'can_delete')::boolean is true,
  'a sender gets a fallback username and can edit/delete their message');

select pg_temp.refused(
  format($q$select public.arena_edit_squad_message(%L::uuid, %L::uuid, 'owner edit')$q$,
    'f0000000-0000-0000-0000-0000000000a1', :'mid'),
  'Only the author', 'the owner cannot edit another member''s message');
select pg_temp.refused(
  format($q$select public.arena_edit_squad_message(%L::uuid, %L::uuid, '   ')$q$,
    'f0000000-0000-0000-0000-0000000000a2', :'mid'),
  'Type a message', 'an edit cannot be blank');
select pg_temp.refused(
  format($q$select public.arena_edit_squad_message(%L::uuid, %L::uuid, %L)$q$,
    'f0000000-0000-0000-0000-0000000000a2', :'mid', repeat('y', 1001)),
  '1000 characters', 'an edited message stays under 1000 characters');

select public.arena_edit_squad_message(
  'f0000000-0000-0000-0000-0000000000a2', :'mid'::uuid,
  '  Revised draft  ') as edited \gset
select pg_temp.expect(
  (:'edited'::jsonb->'message'->>'body') = 'Revised draft'
  and (:'edited'::jsonb->'message'->>'edited_at') is not null,
  'the author can edit their own message');

-- Reply to that message, and verify the quoted preview in the listing.
select public.arena_send_squad_message(
  'f0000000-0000-0000-0000-0000000000a1', :'sid'::uuid,
  'Looks good now', :'mid'::uuid) as reply \gset
select pg_temp.expect(
  (:'reply'::jsonb->'message'->>'reply_to_id') = :'mid'
  and (:'reply'::jsonb->'message'->'reply_to'->>'body') = 'Revised draft'
  and (:'reply'::jsonb->'message'->'reply_to'->>'display_name') = 'writer_2',
  'a reply stores and returns the quoted message');
select public.arena_list_squad_messages(
  'f0000000-0000-0000-0000-0000000000a1', :'sid'::uuid, null, 50) as listed \gset
select pg_temp.expect(
  exists (
    select 1 from jsonb_array_elements(:'listed'::jsonb->'messages') m
    where m->>'body' = 'Looks good now'
      and m->>'reply_to_id' = :'mid'
      and (m->'reply_to'->>'body') = 'Revised draft'),
  'chat listing includes the replied-to preview');
select pg_temp.refused(
  format($q$select public.arena_send_squad_message(%L::uuid, %L::uuid, 'bad reply',
      '00000000-0000-0000-0000-000000000000')$q$,
    'f0000000-0000-0000-0000-0000000000a2', :'sid'),
  'no longer in this squad', 'a reply must target a message in the same squad');

-- Author delete plus reply cleanup: deleting the parent clears the quote.
select (public.arena_delete_squad_message(
  'f0000000-0000-0000-0000-0000000000a2', :'mid'::uuid)->>'deleted')::boolean as del_own \gset
select pg_temp.expect(
  (:'del_own')::boolean
  and exists (
    select 1 from public.squad_messages
    where squad_id = :'sid'::uuid and body = 'Looks good now'
      and reply_to_id is null),
  'the author can delete their own message and replies lose the quote');

select pg_temp.refused(
  format($q$select public.arena_edit_squad_message(%L::uuid, %L::uuid, 'late')$q$,
    'f0000000-0000-0000-0000-0000000000a2', :'mid'),
  'No such message', 'a deleted message cannot be edited');

reset role;
select set_config('request.jwt.claim.sub',
  'f0000000-0000-0000-0000-0000000000a2', false);
set role authenticated;
select pg_temp.refused(
  $$select public.arena_edit_squad_message(
      'f0000000-0000-0000-0000-0000000000a2'::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid, 'x')$$,
  'permission denied', 'signed-in app users cannot call the edit RPC directly');
reset role;
rollback;
select 'PASSED: arena chat edit and names' as result;
