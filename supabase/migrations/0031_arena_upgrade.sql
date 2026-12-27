-- BrainWake database, part 31: Arena upgrade.
--
-- * Unique, case-insensitive usernames on profiles (3-20 letters, digits
--   or underscore). New accounts can choose one at sign-up; existing
--   accounts can save one from the app. Display names still show first.
-- * Named live rooms with shareable links, a minimum of two active
--   players before starting, per-question deadlines (one second of
--   network grace), immediate advance when everybody has answered, and
--   a rematch in the same room/code with fresh questions and setup.
-- * Review of a finished room or challenge, and Arena history for the
--   Reports tab.
-- * App-wide finished-room expiry window (default 24 hours) replacing
--   the old 30-minute retention for cleanup.
-- * Squad member removal (owner or app admin) and member-only squad chat
--   stored in the database. Chat is plain text up to 1000 characters;
--   the squad owner (or an app admin) may delete messages.
--
-- Every new/changed table keeps RLS with no client policies, and every
-- RPC is granted to service_role only. Answer keys are still withheld
-- until the game/question is finished.

-- --------------------------------------------------------------- settings
insert into public.app_config (key, value, note) values
  ('arena_finished_room_hours', '24', 'Hours finished Arena rooms stay viewable before cleanup')
on conflict (key) do nothing;

-- --------------------------------------------------------------- usernames
alter table public.profiles add column if not exists username text;
alter table public.profiles drop constraint if exists profiles_username_format;
alter table public.profiles add constraint profiles_username_format
  check (username is null or username ~ '^[A-Za-z0-9_]{3,20}$');
create unique index if not exists profiles_username_lower_idx
  on public.profiles (lower(username)) where username is not null;

-- New accounts: store the chosen username from sign-up metadata. A bad
-- username or a duplicate refuses the sign-up with a readable message.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  wanted text := nullif(trim(coalesce(new.raw_user_meta_data ->> 'username', '')), '');
begin
  if wanted is not null and wanted !~ '^[A-Za-z0-9_]{3,20}$' then
    raise exception 'Username must be 3 to 20 letters, numbers or underscores.'
      using errcode = '23514';
  end if;
  begin
    insert into public.profiles (id, display_name, username)
    values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name', ''), wanted)
    on conflict (id) do nothing;
  exception when unique_violation then
    raise exception 'That username is already taken.' using errcode = '23505';
  end;
  return new;
end $$;

-- SERVER ONLY. Set or change the caller's username.
create function public.arena_set_username(actor uuid, new_username text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  clean text := trim(coalesce(new_username, ''));
begin
  if not exists (select 1 from public.profiles where id = actor) then
    raise exception 'No such account.' using errcode = 'P0002';
  end if;
  if clean !~ '^[A-Za-z0-9_]{3,20}$' then
    raise exception 'Username must be 3 to 20 letters, numbers or underscores.'
      using errcode = '23514';
  end if;
  begin
    update public.profiles set username = clean where id = actor;
  exception when unique_violation then
    raise exception 'That username is already taken.' using errcode = '23505';
  end;
  return jsonb_build_object('username', clean);
end $$;
revoke all on function public.arena_set_username(uuid, text) from public, anon, authenticated;
grant execute on function public.arena_set_username(uuid, text) to service_role;

-- --------------------------------------------------------- shared helpers

-- A member's display name, never their email. Falls back to 'Learner'
-- when no display name is set, exactly as before. Usernames are handles,
-- not a replacement for the visible display name.
create or replace function public.arena_display_name(who uuid) returns text
language sql stable security definer set search_path = public as $$
  select coalesce(nullif(trim(display_name), ''), 'Learner')
  from public.profiles where id = who;
$$;

create function public.arena_finished_room_hours() returns integer
language sql stable security definer set search_path = public as $$
  select least(greatest(public.arena_config_int('arena_finished_room_hours', 24), 1), 720);
$$;
revoke all on function public.arena_finished_room_hours() from public, anon, authenticated;
grant execute on function public.arena_finished_room_hours() to service_role;

-- ADMIN. User list used by the admin Accounts page; now includes the
-- username and lets the search match it. Owner-only as before.
drop function if exists public.admin_list_users(text, integer, integer);
create function public.admin_list_users(
  search text default '', max_rows integer default 100, skip integer default 0
) returns table (
  id uuid, email text, display_name text, username text, role text,
  plan text, tier text, plan_expires_at timestamptz, created_at timestamptz,
  last_sign_in_at timestamptz, answers bigint, ai_calls bigint
)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'Owner only'; end if;
  return query
    select p.id, u.email::text, p.display_name, p.username, p.role, p.plan, p.tier,
           p.plan_expires_at, u.created_at, u.last_sign_in_at,
           (select count(*) from public.user_attempts a where a.user_id = p.id),
           (select count(*) from public.ai_usage g where g.user_id = p.id)
    from public.profiles p
    join auth.users u on u.id = p.id
    where search = ''
       or u.email ilike '%' || search || '%'
       or p.display_name ilike '%' || search || '%'
       or coalesce(p.username, '') ilike '%' || search || '%'
    order by u.created_at desc
    limit greatest(1, least(max_rows, 500)) offset greatest(0, skip);
end $$;
revoke all on function public.admin_list_users(text, integer, integer) from public, anon;
grant execute on function public.admin_list_users(text, integer, integer) to authenticated;

-- Limits and flags the app shows. Now includes the caller's username and
-- the finished-room expiry window.
create or replace function public.arena_status(actor uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  paid boolean;
  units boolean;
  tz text;
begin
  if not exists (select 1 from public.profiles where id = actor) then
    raise exception 'No such account.' using errcode = 'P0002';
  end if;
  paid := public.account_is_paid(actor);
  units := public.account_has_premium_units(actor);
  tz := coalesce(nullif((
    select value #>> '{}' from public.app_config where key = 'arena_timezone'), ''),
    'Africa/Nairobi');
  return jsonb_build_object(
    'can_host', paid,
    'premium_questions', units,
    'username', (select username from public.profiles where id = actor),
    'room_max_players', least(greatest(public.arena_config_int('arena_room_max_players', 10), 1), 100),
    'max_live_rooms', least(greatest(public.arena_config_int('arena_max_live_rooms', 15), 1), 100),
    'lobby_minutes', least(greatest(public.arena_config_int('arena_lobby_minutes', 30), 1), 1440),
    'retention_minutes', least(greatest(public.arena_config_int('arena_retention_minutes', 30), 1), 1440),
    'finished_room_hours', public.arena_finished_room_hours(),
    'max_questions', least(greatest(public.arena_config_int('arena_max_questions', 20), 1), 50),
    'min_seconds', least(greatest(public.arena_config_int('arena_min_seconds', 5), 1), 120),
    'max_seconds', least(greatest(public.arena_config_int('arena_max_seconds', 120), 1), 300),
    'squad_max_members', least(greatest(public.arena_config_int('squad_max_members', 30), 2), 100),
    'squad_min_answers', least(greatest(public.arena_config_int('squad_min_answers', 10), 1), 1000),
    'timezone', tz,
    'code_alphabet', 'ACDEFHJKMNPRTUVWXY34679'
  );
end $$;

-- ------------------------------------------------------------- live rooms
alter table public.arena_rooms
  add column if not exists name text not null default 'Arena room';
alter table public.arena_rooms drop constraint if exists arena_rooms_name_length;
alter table public.arena_rooms add constraint arena_rooms_name_length
  check (char_length(btrim(name)) between 1 and 60);

-- Room state with the room's name and share link. Never includes answer
-- keys for an unanswered or not-yet-revealed question.
create or replace function public.arena_room_state(viewer uuid, room uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  r public.arena_rooms%rowtype;
  mine public.arena_room_players%rowtype;
  answer_row public.arena_room_answers%rowtype;
  q public.questions%rowtype;
  ended boolean;
  show_scores boolean;
  answered_current boolean := false;
  players_json jsonb;
  question_json jsonb := null;
  answer_json jsonb := null;
  results_json jsonb := '[]'::jsonb;
begin
  select * into r from public.arena_rooms where id = room;
  if not found then
    return null;
  end if;
  ended := r.status in ('finished', 'cancelled', 'expired');
  show_scores := ended or r.reveal_mode = 'each';

  select * into mine from public.arena_room_players p
    where p.room_id = room and p.user_id = viewer;
  if mine.user_id is not null and r.status = 'playing' then
    answered_current := exists (
      select 1 from public.arena_room_answers a
      where a.room_id = room and a.user_id = viewer
        and a.position = r.current_index);
  end if;

  select coalesce(jsonb_agg(
      jsonb_build_object(
        'user_id', p.user_id,
        'display_name', coalesce(public.arena_display_name(p.user_id), 'Learner'),
        'is_host', p.user_id = r.host_id,
        'is_you', p.user_id = viewer,
        'joined_at', p.joined_at,
        'left', p.left_at is not null,
        'answered_current', case when r.status = 'playing' then exists (
          select 1 from public.arena_room_answers a
          where a.room_id = room and a.user_id = p.user_id
            and a.position = r.current_index)
          else false end
      ) || case when show_scores then jsonb_build_object(
        'score', p.score,
        'correct_count', p.correct_count,
        'answered_count', p.answered_count,
        'total_time_ms', p.total_time_ms
      ) else '{}'::jsonb end
      order by (p.user_id = r.host_id) desc, p.joined_at, p.user_id
    ), '[]'::jsonb)
    into players_json
  from public.arena_room_players p
  where p.room_id = room;

  if r.status = 'playing' and mine.user_id is not null
     and mine.left_at is null and not answered_current then
    select qq.* into q
      from public.arena_room_questions rq
      join public.questions qq on qq.id = rq.question_id
      where rq.room_id = room and rq.position = r.current_index;
    if found then
      question_json := jsonb_build_object(
        'position', r.current_index,
        'id', q.id,
        'type', q.type,
        'text', q.text,
        'options', q.options,
        'image_path', q.image_path
      );
    end if;
  elsif r.status = 'playing' and mine.user_id is not null and answered_current then
    select a.* into answer_row from public.arena_room_answers a
      where a.room_id = room and a.user_id = viewer
        and a.position = r.current_index;
    if found then
      answer_json := jsonb_build_object(
        'position', answer_row.position,
        'question_id', answer_row.question_id,
        'answered_at', answer_row.answered_at,
        'submitted', true
      );
      if show_scores then
        select qq.* into q from public.questions qq where qq.id = answer_row.question_id;
        answer_json := answer_json || jsonb_build_object(
          'answer', answer_row.answer,
          'correct', answer_row.correct,
          'elapsed_ms', answer_row.elapsed_ms,
          'points', answer_row.points,
          'correct_answer', q.answer,
          'alt_answers', q.alt_answers,
          'explanation', q.explanation
        );
      end if;
    end if;
  end if;

  if ended then
    select coalesce(jsonb_agg(row_json
        order by sort_score desc, sort_time asc, sort_name asc, sort_id asc), '[]'::jsonb)
      into results_json
    from (
      select p.score as sort_score,
             p.total_time_ms as sort_time,
             lower(coalesce(public.arena_display_name(p.user_id), 'Learner')) as sort_name,
             p.user_id as sort_id,
             jsonb_build_object(
               'rank', rank() over (order by p.score desc),
               'user_id', p.user_id,
               'display_name', coalesce(public.arena_display_name(p.user_id), 'Learner'),
               'is_you', p.user_id = viewer,
               'score', p.score,
               'correct_count', p.correct_count,
               'answered_count', p.answered_count,
               'total_time_ms', p.total_time_ms,
               'left', p.left_at is not null
             ) as row_json
      from public.arena_room_players p
      where p.room_id = room
    ) ranked;
  end if;

  return jsonb_build_object(
    'room', jsonb_build_object(
      'id', r.id,
      'code', r.code,
      'name', r.name,
      'share_url', 'https://brainoclock.onrender.com/join.html?room=' || r.code,
      'host_id', r.host_id,
      'host_name', coalesce(public.arena_display_name(r.host_id), 'Learner'),
      'status', r.status,
      'question_count', r.question_count,
      'seconds_per_question', r.seconds_per_question,
      'reveal_mode', r.reveal_mode,
      'uses_premium', r.uses_premium,
      'current_index', r.current_index,
      'question_started_at', r.question_started_at,
      'question_deadline', r.question_deadline,
      'expires_at', r.expires_at,
      'started_at', r.started_at,
      'finished_at', r.finished_at,
      'created_at', r.created_at,
      'is_host', r.host_id = viewer,
      'server_time', now()
    ),
    'players', players_json,
    'you', case when mine.user_id is null then null else
      jsonb_build_object(
        'user_id', mine.user_id,
        'left', mine.left_at is not null,
        'answered_current', answered_current
      ) || case when show_scores then jsonb_build_object(
        'score', mine.score,
        'correct_count', mine.correct_count,
        'answered_count', mine.answered_count,
        'total_time_ms', mine.total_time_ms
      ) else '{}'::jsonb end
    end,
    'question', question_json,
    'your_answer', answer_json,
    'results', results_json
  );
end $$;
revoke all on function public.arena_room_state(uuid, uuid) from public, anon, authenticated;
grant execute on function public.arena_room_state(uuid, uuid) to service_role;

-- Per-question timeline. A question lives until its deadline plus one
-- second of network grace, or moves on immediately once every active
-- player has answered. The next question gets its own full deadline.
create or replace function public.arena_sync_room(room_id uuid) returns void
language plpgsql volatile security definer set search_path = public as $$
declare
  r public.arena_rooms%rowtype;
  active_count integer;
  all_answered boolean;
  next_start timestamptz;
  next_deadline timestamptz;
  remaining integer;
begin
  select * into r from public.arena_rooms where id = room_id for update;
  if not found then
    return;
  end if;

  if r.status = 'lobby' then
    if r.expires_at <= now() then
      update public.arena_rooms
        set status = 'expired', finished_at = coalesce(finished_at, expires_at)
        where id = r.id;
    end if;
    return;
  end if;

  if r.status <> 'playing' or r.started_at is null then
    return;
  end if;

  if r.current_index < 1 then
    update public.arena_rooms
      set current_index = 1,
          question_started_at = coalesce(question_started_at, now()),
          question_deadline = coalesce(question_deadline,
            coalesce(question_started_at, now()) + make_interval(secs => r.seconds_per_question))
      where id = r.id;
    select * into r from public.arena_rooms where id = room_id;
  end if;

  loop
    if r.question_started_at is null or r.question_deadline is null then
      next_start := now();
      next_deadline := next_start + make_interval(secs => r.seconds_per_question);
      remaining := greatest(r.question_count - r.current_index + 1, 1);
      update public.arena_rooms
        set question_started_at = next_start,
            question_deadline = next_deadline,
            expires_at = next_start + make_interval(secs => remaining * (r.seconds_per_question + 1))
        where id = r.id;
      r.question_started_at := next_start;
      r.question_deadline := next_deadline;
    end if;

    select count(*) into active_count
      from public.arena_room_players p
      where p.room_id = r.id and p.left_at is null;
    all_answered := active_count > 0 and not exists (
      select 1 from public.arena_room_players p
      where p.room_id = r.id and p.left_at is null
        and not exists (
          select 1 from public.arena_room_answers a
          where a.room_id = r.id and a.user_id = p.user_id
            and a.position = r.current_index
        )
    );

    if not all_answered and now() <= r.question_deadline + interval '1 second' then
      return;
    end if;

    if r.current_index >= r.question_count then
      update public.arena_rooms
        set status = 'finished', finished_at = coalesce(finished_at, now())
        where id = r.id and status = 'playing';
      return;
    end if;

    next_start := now();
    next_deadline := next_start + make_interval(secs => r.seconds_per_question);
    remaining := r.question_count - r.current_index;
    update public.arena_rooms
      set current_index = r.current_index + 1,
          question_started_at = next_start,
          question_deadline = next_deadline,
          expires_at = next_start + make_interval(secs => remaining * (r.seconds_per_question + 1))
      where id = r.id;
    r.current_index := r.current_index + 1;
    r.question_started_at := next_start;
    r.question_deadline := next_deadline;
  end loop;
end $$;
revoke all on function public.arena_sync_room(uuid) from public, anon, authenticated;
grant execute on function public.arena_sync_room(uuid) to service_role;

-- Running totals; also nudge the room so an answer from the last active
-- player advances the question straight away.
create or replace function public.arena_room_answer_totals() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.arena_room_players
    set score = score + new.points,
        correct_count = correct_count + case when new.correct then 1 else 0 end,
        answered_count = answered_count + 1,
        total_time_ms = total_time_ms + case when new.correct then new.elapsed_ms else 0 end
    where room_id = new.room_id and user_id = new.user_id;
  perform public.arena_sync_room(new.room_id);
  return new;
end $$;

-- --------------------------------------------------------------- room RPCs

-- Drop the old 6-argument form before adding the required room name.
drop function if exists public.arena_create_room(uuid, text[], text[], integer, integer, text);
create function public.arena_create_room(
  actor uuid,
  topics text[] default null,
  units text[] default null,
  question_count integer default null,
  seconds_per_question integer default null,
  reveal_mode text default 'each',
  room_name text default null
) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  clean_name text := trim(coalesce(room_name, ''));
  given_topics text[];
  given_units text[];
  clean_topics text[];
  max_q integer := least(greatest(public.arena_config_int('arena_max_questions', 20), 1), 50);
  min_sec integer := least(greatest(public.arena_config_int('arena_min_seconds', 5), 1), 120);
  max_sec integer := least(greatest(public.arena_config_int('arena_max_seconds', 120), 1), 300);
  max_rooms integer := least(greatest(public.arena_config_int('arena_max_live_rooms', 15), 1), 100);
  lobby_min integer := least(greatest(public.arena_config_int('arena_lobby_minutes', 30), 1), 1440);
  available integer;
  live_rooms integer;
  new_id uuid;
  new_code text;
  attempt integer;
begin
  if not exists (select 1 from public.profiles where id = actor) then
    raise exception 'No such account.' using errcode = 'P0002';
  end if;
  if char_length(clean_name) < 1 or char_length(clean_name) > 60 then
    raise exception 'Give your room a name of 1 to 60 characters.' using errcode = '23514';
  end if;
  if not public.account_is_paid(actor) then
    raise exception 'Live rooms need a paid plan.' using errcode = '42501';
  end if;
  if question_count is null or question_count < 1 or question_count > max_q then
    raise exception 'Choose between 1 and % questions.', max_q using errcode = '23514';
  end if;
  if max_sec < min_sec then
    max_sec := min_sec;
  end if;
  if seconds_per_question is null
     or seconds_per_question < min_sec or seconds_per_question > max_sec then
    raise exception 'Choose % to % seconds per question.', min_sec, max_sec
      using errcode = '23514';
  end if;
  if reveal_mode is null or reveal_mode not in ('each', 'end') then
    raise exception 'Choose to reveal each answer or at the end.' using errcode = '23514';
  end if;

  select coalesce(array_agg(distinct x order by x), '{}'::text[]) into given_topics
    from (select trim(coalesce(t, '')) as x
          from unnest(coalesce(arena_create_room.topics, '{}'::text[])) t
          where trim(coalesce(t, '')) <> '') s;
  select coalesce(array_agg(distinct x order by x), '{}'::text[]) into given_units
    from (select trim(coalesce(u, '')) as x
          from unnest(coalesce(arena_create_room.units, '{}'::text[])) u
          where trim(coalesce(u, '')) <> '') s;
  if cardinality(given_topics) = 0 and cardinality(given_units) = 0 then
    raise exception 'Choose at least one topic.' using errcode = '23514';
  end if;
  if exists (select 1 from unnest(given_topics) x
             where not exists (
               select 1 from public.topics t where t.id = x and t.deleted_at is null)) then
    raise exception 'One of the chosen topics is not available.' using errcode = '23514';
  end if;
  if exists (select 1 from unnest(given_units) x
             where not exists (
               select 1 from public.units u where u.id = x and u.deleted_at is null)) then
    raise exception 'One of the chosen units is not available.' using errcode = '23514';
  end if;

  select coalesce(array_agg(distinct t.id order by t.id), '{}'::text[]) into clean_topics
    from public.topics t
    where t.deleted_at is null
      and (t.id = any(given_topics) or t.unit_id = any(given_units));
  if cardinality(clean_topics) < 1 then
    raise exception 'Those topics have no questions ready for Arena.' using errcode = '23514';
  end if;
  if cardinality(clean_topics) > 50 then
    raise exception 'Choose at most 50 topics per room.' using errcode = '23514';
  end if;

  select count(*) into available
    from public.questions q
    where q.topic_id = any(clean_topics)
      and q.status = 'published' and q.deleted_at is null and not q.long_answer;
  if available < question_count then
    raise exception 'Those topics have only % questions ready for Arena.', available
      using errcode = '23514';
  end if;

  perform public.arena_cleanup();
  select count(*) into live_rooms
    from public.arena_rooms
    where status in ('lobby', 'playing') and expires_at > now();
  if live_rooms >= max_rooms then
    raise exception 'There are too many live rooms right now. Try again shortly.'
      using errcode = '55000';
  end if;

  for attempt in 1..20 loop
    new_code := public.arena_new_code();
    begin
      insert into public.arena_rooms
        (code, name, host_id, question_count, seconds_per_question, reveal_mode,
         uses_premium, expires_at)
      values
        (new_code, clean_name, actor, question_count, seconds_per_question, reveal_mode,
         false, now() + make_interval(mins => lobby_min))
      returning id into new_id;
      exit;
    exception when unique_violation then
      if attempt = 20 then
        raise exception 'Could not make a new room code. Try again.' using errcode = '55000';
      end if;
    end;
  end loop;

  insert into public.arena_room_topics (room_id, topic_id)
  select new_id, t from unnest(clean_topics) t;

  insert into public.arena_room_questions (room_id, position, question_id)
  select new_id, (row_number() over ())::smallint, picked.id
    from (
      select q.id
      from public.questions q
      where q.topic_id = any(clean_topics)
        and q.status = 'published' and q.deleted_at is null and not q.long_answer
      order by random()
      limit question_count
    ) picked;

  update public.arena_rooms r
    set uses_premium = exists (
      select 1
      from public.arena_room_questions rq
      join public.questions q on q.id = rq.question_id
      join public.topics t on t.id = q.topic_id
      where rq.room_id = r.id and t.access = 'paid')
    where r.id = new_id;

  insert into public.arena_room_players (room_id, user_id)
  values (new_id, actor);

  return public.arena_room_state(actor, new_id);
end $$;
revoke all on function public.arena_create_room(uuid, text[], text[], integer, integer, text, text)
  from public, anon, authenticated;
grant execute on function public.arena_create_room(uuid, text[], text[], integer, integer, text, text)
  to service_role;

create or replace function public.arena_list_rooms(actor uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  result jsonb;
  rid uuid;
begin
  if not exists (select 1 from public.profiles where id = actor) then
    raise exception 'No such account.' using errcode = 'P0002';
  end if;
  perform public.arena_cleanup();
  for rid in
    select r.id
    from public.arena_room_players p
    join public.arena_rooms r on r.id = p.room_id
    where p.user_id = actor and p.left_at is null
    order by r.created_at desc, r.id
    limit 20
  loop
    perform public.arena_sync_room(rid);
  end loop;

  select coalesce(jsonb_agg(row_json order by created_at desc, room_id), '[]'::jsonb)
    into result
  from (
    select r.created_at, r.id as room_id,
      jsonb_build_object(
        'id', r.id,
        'code', r.code,
        'name', r.name,
        'share_url', 'https://brainoclock.onrender.com/join.html?room=' || r.code,
        'host_id', r.host_id,
        'host_name', coalesce(public.arena_display_name(r.host_id), 'Learner'),
        'status', r.status,
        'question_count', r.question_count,
        'seconds_per_question', r.seconds_per_question,
        'reveal_mode', r.reveal_mode,
        'uses_premium', r.uses_premium,
        'current_index', r.current_index,
        'expires_at', r.expires_at,
        'started_at', r.started_at,
        'finished_at', r.finished_at,
        'created_at', r.created_at,
        'is_host', r.host_id = actor,
        'is_member', true,
        'player_count', (
          select count(*) from public.arena_room_players x
          where x.room_id = r.id and x.left_at is null),
        'your_score', p.score,
        'your_answered', p.answered_count
      ) as row_json
    from public.arena_room_players p
    join public.arena_rooms r on r.id = p.room_id
    where p.user_id = actor and p.left_at is null
    order by r.created_at desc
    limit 20
  ) rows;
  return jsonb_build_object('rooms', result);
end $$;

-- Refresh a room: sync timeline, then refuse rooms past the finished-room
-- expiry window.
create or replace function public.arena_get_room(actor uuid, room uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  r public.arena_rooms%rowtype;
begin
  select * into r from public.arena_rooms where id = room;
  if not found then
    raise exception 'No such room.' using errcode = 'P0002';
  end if;
  perform public.arena_sync_room(r.id);
  select * into r from public.arena_rooms where id = room;
  if r.status in ('finished', 'cancelled', 'expired')
     and coalesce(r.finished_at, r.expires_at)
       <= now() - make_interval(hours => public.arena_finished_room_hours()) then
    delete from public.arena_rooms where id = room;
    raise exception 'This room is no longer available.' using errcode = 'P0002';
  end if;
  if not exists (
    select 1 from public.arena_room_players p
    where p.room_id = room and p.user_id = actor and p.left_at is null
  ) then
    raise exception 'You are not in this room.' using errcode = '42501';
  end if;
  update public.arena_room_players
    set last_seen_at = now()
    where room_id = room and user_id = actor;
  return public.arena_room_state(actor, room);
end $$;

-- Host starts the game. At least two active players are required.
create or replace function public.arena_start_room(actor uuid, room uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  r public.arena_rooms%rowtype;
  started timestamptz := now();
  active_count integer;
  total_window integer;
begin
  select * into r from public.arena_rooms where id = room for update;
  if not found then
    raise exception 'No such room.' using errcode = 'P0002';
  end if;
  if not exists (
    select 1 from public.arena_room_players p
    where p.room_id = room and p.user_id = actor and p.left_at is null
  ) then
    raise exception 'You are not in this room.' using errcode = '42501';
  end if;
  if r.host_id <> actor then
    raise exception 'Only the host can start the room.' using errcode = '42501';
  end if;
  if r.status = 'lobby' and r.expires_at <= now() then
    update public.arena_rooms
      set status = 'expired', finished_at = coalesce(finished_at, expires_at)
      where id = r.id;
    raise exception 'This room has expired.' using errcode = '23514';
  end if;
  if r.status = 'playing' then
    raise exception 'This game has already started.' using errcode = '55000';
  end if;
  if r.status <> 'lobby' then
    raise exception 'This room has ended.' using errcode = '23514';
  end if;
  select count(*) into active_count
    from public.arena_room_players p
    where p.room_id = room and p.left_at is null;
  if active_count < 2 then
    raise exception 'At least 2 players are needed to start.' using errcode = '23514';
  end if;

  total_window := r.question_count * (r.seconds_per_question + 1);
  update public.arena_rooms
    set status = 'playing',
        current_index = 1,
        started_at = started,
        question_started_at = started,
        question_deadline = started + make_interval(secs => r.seconds_per_question),
        finished_at = null,
        expires_at = started + make_interval(secs => total_window)
    where id = r.id;
  return public.arena_room_state(actor, r.id);
end $$;

-- Host sets up a fresh game in the same finished room/code. Players stay;
-- scores and answers reset; new topics/questions/count/timing are used.
create function public.arena_rematch_room(
  actor uuid,
  room uuid,
  topics text[] default null,
  units text[] default null,
  question_count integer default null,
  seconds_per_question integer default null,
  reveal_mode text default 'each'
) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
#variable_conflict use_column
declare
  r public.arena_rooms%rowtype;
  started timestamptz := now();
  given_topics text[];
  given_units text[];
  clean_topics text[];
  max_q integer := least(greatest(public.arena_config_int('arena_max_questions', 20), 1), 50);
  min_sec integer := least(greatest(public.arena_config_int('arena_min_seconds', 5), 1), 120);
  max_sec integer := least(greatest(public.arena_config_int('arena_max_seconds', 120), 1), 300);
  available integer;
  active_count integer;
  total_window integer;
begin
  select * into r from public.arena_rooms where id = room for update;
  if not found then
    raise exception 'No such room.' using errcode = 'P0002';
  end if;
  if not exists (select 1 from public.profiles where id = actor) then
    raise exception 'No such account.' using errcode = 'P0002';
  end if;
  if r.host_id <> actor then
    raise exception 'Only the host can start a rematch.' using errcode = '42501';
  end if;
  if r.status <> 'finished' then
    raise exception 'Finish the game before starting a rematch.' using errcode = '23514';
  end if;
  if coalesce(r.finished_at, r.expires_at)
     <= now() - make_interval(hours => public.arena_finished_room_hours()) then
    raise exception 'This room is no longer available.' using errcode = 'P0002';
  end if;
  if not public.account_is_paid(actor) then
    raise exception 'Live rooms need a paid plan.' using errcode = '42501';
  end if;
  select count(*) into active_count
    from public.arena_room_players p
    where p.room_id = room and p.left_at is null;
  if active_count < 2 then
    raise exception 'At least 2 players are needed to start.' using errcode = '23514';
  end if;
  if question_count is null or question_count < 1 or question_count > max_q then
    raise exception 'Choose between 1 and % questions.', max_q using errcode = '23514';
  end if;
  if max_sec < min_sec then
    max_sec := min_sec;
  end if;
  if seconds_per_question is null
     or seconds_per_question < min_sec or seconds_per_question > max_sec then
    raise exception 'Choose % to % seconds per question.', min_sec, max_sec
      using errcode = '23514';
  end if;
  if reveal_mode is null or reveal_mode not in ('each', 'end') then
    raise exception 'Choose to reveal each answer or at the end.' using errcode = '23514';
  end if;

  select coalesce(array_agg(distinct x order by x), '{}'::text[]) into given_topics
    from (select trim(coalesce(t, '')) as x
          from unnest(coalesce(arena_rematch_room.topics, '{}'::text[])) t
          where trim(coalesce(t, '')) <> '') s;
  select coalesce(array_agg(distinct x order by x), '{}'::text[]) into given_units
    from (select trim(coalesce(u, '')) as x
          from unnest(coalesce(arena_rematch_room.units, '{}'::text[])) u
          where trim(coalesce(u, '')) <> '') s;
  if cardinality(given_topics) = 0 and cardinality(given_units) = 0 then
    raise exception 'Choose at least one topic.' using errcode = '23514';
  end if;
  if exists (select 1 from unnest(given_topics) x
             where not exists (
               select 1 from public.topics t where t.id = x and t.deleted_at is null)) then
    raise exception 'One of the chosen topics is not available.' using errcode = '23514';
  end if;
  if exists (select 1 from unnest(given_units) x
             where not exists (
               select 1 from public.units u where u.id = x and u.deleted_at is null)) then
    raise exception 'One of the chosen units is not available.' using errcode = '23514';
  end if;
  select coalesce(array_agg(distinct t.id order by t.id), '{}'::text[]) into clean_topics
    from public.topics t
    where t.deleted_at is null
      and (t.id = any(given_topics) or t.unit_id = any(given_units));
  if cardinality(clean_topics) < 1 then
    raise exception 'Those topics have no questions ready for Arena.' using errcode = '23514';
  end if;
  if cardinality(clean_topics) > 50 then
    raise exception 'Choose at most 50 topics per room.' using errcode = '23514';
  end if;
  select count(*) into available
    from public.questions q
    where q.topic_id = any(clean_topics)
      and q.status = 'published' and q.deleted_at is null and not q.long_answer;
  if available < question_count then
    raise exception 'Those topics have only % questions ready for Arena.', available
      using errcode = '23514';
  end if;

  delete from public.arena_room_answers where room_id = r.id;
  delete from public.arena_room_questions where room_id = r.id;
  delete from public.arena_room_topics where room_id = r.id;
  insert into public.arena_room_topics (room_id, topic_id)
  select r.id, t from unnest(clean_topics) t;
  insert into public.arena_room_questions (room_id, position, question_id)
  select r.id, (row_number() over ())::smallint, picked.id
    from (
      select q.id
      from public.questions q
      where q.topic_id = any(clean_topics)
        and q.status = 'published' and q.deleted_at is null and not q.long_answer
      order by random()
      limit question_count
    ) picked;
  update public.arena_room_players
    set score = 0, correct_count = 0, answered_count = 0, total_time_ms = 0
    where room_id = r.id;
  total_window := question_count * (seconds_per_question + 1);
  update public.arena_rooms
    set question_count = arena_rematch_room.question_count,
        seconds_per_question = arena_rematch_room.seconds_per_question,
        reveal_mode = arena_rematch_room.reveal_mode,
        uses_premium = exists (
          select 1
          from public.arena_room_questions rq
          join public.questions q on q.id = rq.question_id
          join public.topics t on t.id = q.topic_id
          where rq.room_id = r.id and t.access = 'paid'),
        status = 'playing',
        current_index = 1,
        started_at = started,
        question_started_at = started,
        question_deadline = started + make_interval(secs => seconds_per_question),
        finished_at = null,
        expires_at = started + make_interval(secs => total_window)
    where id = r.id;
  return public.arena_room_state(actor, r.id);
end $$;
revoke all on function public.arena_rematch_room(uuid, uuid, text[], text[], integer, integer, text)
  from public, anon, authenticated;
grant execute on function public.arena_rematch_room(uuid, uuid, text[], text[], integer, integer, text)
  to service_role;

-- Leaving a room while playing may leave the remaining active players done.
create or replace function public.arena_leave_room(actor uuid, room uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  r public.arena_rooms%rowtype;
  mine public.arena_room_players%rowtype;
  ended boolean := false;
begin
  select * into r from public.arena_rooms where id = room for update;
  if not found then
    raise exception 'No such room.' using errcode = 'P0002';
  end if;
  select * into mine from public.arena_room_players p
    where p.room_id = room and p.user_id = actor for update;
  if not found or mine.left_at is not null then
    raise exception 'You are not in this room.' using errcode = '42501';
  end if;

  if r.host_id = actor and r.status in ('lobby', 'playing') then
    update public.arena_rooms
      set status = 'cancelled', finished_at = coalesce(finished_at, now())
      where id = r.id;
    r.status := 'cancelled';
    ended := true;
  end if;
  update public.arena_room_players
    set left_at = now()
    where room_id = r.id and user_id = actor;
  if not ended and r.status = 'playing' then
    perform public.arena_sync_room(r.id);
    select * into r from public.arena_rooms where id = r.id;
  end if;
  return jsonb_build_object(
    'left', true,
    'room_ended', ended,
    'status', r.status
  );
end $$;
revoke all on function public.arena_leave_room(uuid, uuid) from public, anon, authenticated;
grant execute on function public.arena_leave_room(uuid, uuid) to service_role;

-- ------------------------------------------------------------- reviews/history

create function public.arena_room_review(actor uuid, room uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  r public.arena_rooms%rowtype;
  questions_json jsonb;
  state jsonb;
begin
  select * into r from public.arena_rooms where id = room;
  if not found then
    raise exception 'No such room.' using errcode = 'P0002';
  end if;
  perform public.arena_sync_room(room);
  select * into r from public.arena_rooms where id = room;
  if not exists (
    select 1 from public.arena_room_players p
    where p.room_id = room and p.user_id = actor
  ) then
    raise exception 'You are not in this room.' using errcode = '42501';
  end if;
  if r.status not in ('finished', 'cancelled', 'expired') then
    raise exception 'Finish the game before reviewing it.' using errcode = '23514';
  end if;
  if coalesce(r.finished_at, r.expires_at)
     <= now() - make_interval(hours => public.arena_finished_room_hours()) then
    raise exception 'This room is no longer available.' using errcode = 'P0002';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
      'position', rq.position,
      'id', q.id,
      'type', q.type,
      'text', q.text,
      'options', q.options,
      'image_path', q.image_path,
      'correct_answer', q.answer,
      'alt_answers', q.alt_answers,
      'explanation', q.explanation,
      'your_answer', case when a.room_id is null then null else jsonb_build_object(
        'answer', a.answer,
        'correct', a.correct,
        'elapsed_ms', a.elapsed_ms,
        'points', a.points,
        'answered_at', a.answered_at
      ) end
    ) order by rq.position), '[]'::jsonb)
    into questions_json
  from public.arena_room_questions rq
  join public.questions q on q.id = rq.question_id
  left join public.arena_room_answers a
    on a.room_id = rq.room_id and a.position = rq.position and a.user_id = actor
  where rq.room_id = room;
  state := public.arena_room_state(actor, room);
  return state || jsonb_build_object('questions', questions_json);
end $$;
revoke all on function public.arena_room_review(uuid, uuid) from public, anon, authenticated;
grant execute on function public.arena_room_review(uuid, uuid) to service_role;

create function public.arena_challenge_review(actor uuid, challenge uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  c public.squad_challenges%rowtype;
  p public.squad_challenge_plays%rowtype;
  questions_json jsonb;
begin
  select * into c from public.squad_challenges where id = challenge;
  if not found then
    raise exception 'No such challenge.' using errcode = 'P0002';
  end if;
  if not exists (select 1 from public.squad_members
                 where squad_id = c.squad_id and user_id = actor) then
    raise exception 'You are not in this squad.' using errcode = '42501';
  end if;
  select * into p from public.squad_challenge_plays
    where challenge_id = challenge and user_id = actor;
  if not found then
    raise exception 'You have not played this challenge.' using errcode = 'P0002';
  end if;
  if p.status not in ('finished', 'expired') then
    raise exception 'Finish the challenge before reviewing it.' using errcode = '23514';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
      'position', cq.position,
      'id', q.id,
      'type', q.type,
      'text', q.text,
      'options', q.options,
      'image_path', q.image_path,
      'correct_answer', q.answer,
      'alt_answers', q.alt_answers,
      'explanation', q.explanation,
      'your_answer', case when a.play_id is null then null else jsonb_build_object(
        'answer', a.answer,
        'correct', a.correct,
        'elapsed_ms', a.elapsed_ms,
        'points', a.points,
        'answered_at', a.answered_at
      ) end
    ) order by cq.position), '[]'::jsonb)
    into questions_json
  from public.squad_challenge_questions cq
  join public.questions q on q.id = cq.question_id
  left join public.squad_play_answers a
    on a.play_id = p.id and a.position = cq.position
  where cq.challenge_id = challenge;
  return jsonb_build_object(
    'challenge', public.arena_challenge_json(challenge, actor),
    'play', public.arena_play_json(p),
    'questions', questions_json
  );
end $$;
revoke all on function public.arena_challenge_review(uuid, uuid) from public, anon, authenticated;
grant execute on function public.arena_challenge_review(uuid, uuid) to service_role;

-- Attempts for the Reports > Arena tab: live rooms and squad challenges.
create function public.arena_history(actor uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  rooms_json jsonb;
  challenges_json jsonb;
  hours integer := public.arena_finished_room_hours();
begin
  if not exists (select 1 from public.profiles where id = actor) then
    raise exception 'No such account.' using errcode = 'P0002';
  end if;
  perform public.arena_cleanup();

  select coalesce(jsonb_agg(row_json
      order by sort_at desc nulls last, room_id), '[]'::jsonb)
    into rooms_json
  from (
    select coalesce(r.finished_at, r.started_at, r.created_at) as sort_at,
           r.id as room_id,
           jsonb_build_object(
             'kind', 'room',
             'id', r.id,
             'code', r.code,
             'name', r.name,
             'status', r.status,
             'host_id', r.host_id,
             'host_name', coalesce(public.arena_display_name(r.host_id), 'Learner'),
             'question_count', r.question_count,
             'seconds_per_question', r.seconds_per_question,
             'player_count', (
               select count(*) from public.arena_room_players x
               where x.room_id = r.id and x.left_at is null),
             'your_score', p.score,
             'your_correct', p.correct_count,
             'your_answered', p.answered_count,
             'your_time_ms', p.total_time_ms,
             'joined_at', p.joined_at,
             'left', p.left_at is not null,
             'created_at', r.created_at,
             'started_at', r.started_at,
             'finished_at', r.finished_at,
             'can_review', r.status in ('finished', 'cancelled', 'expired')
               and coalesce(r.finished_at, r.expires_at)
                   > now() - make_interval(hours => hours)
           ) as row_json
    from public.arena_room_players p
    join public.arena_rooms r on r.id = p.room_id
    where p.user_id = actor
    order by coalesce(r.finished_at, r.started_at, r.created_at) desc nulls last, r.id
    limit 50
  ) rows;

  select coalesce(jsonb_agg(row_json
      order by sort_at desc nulls last, play_id), '[]'::jsonb)
    into challenges_json
  from (
    select coalesce(p.finished_at, p.started_at) as sort_at,
           p.id as play_id,
           jsonb_build_object(
             'kind', 'challenge',
             'id', p.id,
             'challenge_id', c.id,
             'squad_id', c.squad_id,
             'squad_name', s.name,
             'status', p.status,
             'challenge_status', case
               when c.status = 'open' and c.deadline <= now() then 'expired'
               else c.status end,
             'question_count', c.question_count,
             'score', p.score,
             'correct_count', p.correct_count,
             'answered_count', p.answered_count,
             'total_time_ms', p.total_time_ms,
             'started_at', p.started_at,
             'finished_at', p.finished_at,
             'deadline', c.deadline,
             'can_review', p.status in ('finished', 'expired')
           ) as row_json
    from public.squad_challenge_plays p
    join public.squad_challenges c on c.id = p.challenge_id
    join public.squads s on s.id = c.squad_id
    where p.user_id = actor
    order by coalesce(p.finished_at, p.started_at) desc nulls last, p.id
    limit 50
  ) rows;

  return jsonb_build_object('rooms', rooms_json, 'challenges', challenges_json);
end $$;
revoke all on function public.arena_history(uuid) from public, anon, authenticated;
grant execute on function public.arena_history(uuid) to service_role;

-- --------------------------------------------------------------- cleanup
create or replace function public.arena_cleanup() returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  lobby_expired integer;
  live_expired integer;
  challenges_expired integer;
  rooms_deleted integer;
  retention interval;
begin
  retention := make_interval(hours => public.arena_finished_room_hours());

  update public.arena_rooms
    set status = 'expired', finished_at = coalesce(finished_at, expires_at)
    where status = 'lobby' and expires_at <= now();
  get diagnostics lobby_expired = row_count;

  update public.arena_rooms
    set status = 'expired', finished_at = coalesce(finished_at, expires_at)
    where status = 'playing' and expires_at <= now();
  get diagnostics live_expired = row_count;

  update public.squad_challenges
    set status = 'expired', closed_at = coalesce(closed_at, deadline)
    where status in ('pending', 'open') and deadline <= now();
  get diagnostics challenges_expired = row_count;

  delete from public.arena_rooms
    where status in ('finished', 'cancelled', 'expired')
      and coalesce(finished_at, expires_at) <= now() - retention;
  get diagnostics rooms_deleted = row_count;

  return jsonb_build_object(
    'lobby_expired', lobby_expired,
    'live_expired', live_expired,
    'challenges_expired', challenges_expired,
    'rooms_deleted', rooms_deleted
  );
end $$;
revoke all on function public.arena_cleanup() from public, anon, authenticated;
grant execute on function public.arena_cleanup() to service_role;

-- --------------------------------------------------------------- squads
-- Add share link and admin flag to the squad detail.
create or replace function public.arena_squad_json(viewer uuid, squad uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'squad', jsonb_build_object(
      'id', s.id,
      'name', s.name,
      'owner_id', s.owner_id,
      'owner_name', coalesce(public.arena_display_name(s.owner_id), 'Learner'),
      'invite_code', s.invite_code,
      'share_url', 'https://brainoclock.onrender.com/join.html?squad=' || s.invite_code,
      'ranking_stats', to_jsonb(s.ranking_stats),
      'is_owner', s.owner_id = viewer,
      'is_admin', exists (select 1 from public.profiles p
                          where p.id = viewer and p.role = 'admin'),
      'your_role', m.role,
      'member_count', (select count(*) from public.squad_members x where x.squad_id = s.id),
      'created_at', s.created_at,
      'updated_at', s.updated_at
    ),
    'members', coalesce((
      select jsonb_agg(jsonb_build_object(
        'user_id', mm.user_id,
        'display_name', coalesce(public.arena_display_name(mm.user_id), 'Learner'),
        'role', mm.role,
        'joined_at', mm.joined_at,
        'is_you', mm.user_id = viewer
      ) order by (mm.role = 'owner') desc, mm.joined_at, mm.user_id)
      from public.squad_members mm
      where mm.squad_id = s.id), '[]'::jsonb),
    'pending_proposals', coalesce((
      select jsonb_agg(public.arena_challenge_json(c.id, viewer)
                       order by c.created_at desc)
      from public.squad_challenges c
      where c.squad_id = s.id and c.status = 'pending'
        and s.owner_id = viewer
        and c.deadline > now()), '[]'::jsonb),
    'my_pending', coalesce((
      select jsonb_agg(public.arena_challenge_json(c.id, viewer)
                       order by c.created_at desc)
      from public.squad_challenges c
      where c.squad_id = s.id and c.status = 'pending'
        and c.proposed_by = viewer and c.deadline > now()), '[]'::jsonb),
    'open_challenges', (
      select count(*) from public.squad_challenges c
      where c.squad_id = s.id and c.status = 'open' and c.deadline > now()),
    'unread_notices', (
      select count(*) from public.squad_notices n
      where n.squad_id = s.id and n.user_id = viewer and n.read_at is null)
  )
  from public.squads s
  join public.squad_members m on m.squad_id = s.id and m.user_id = viewer
  where s.id = squad;
$$;

create or replace function public.arena_list_squads(actor uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  result jsonb;
begin
  if not exists (select 1 from public.profiles where id = actor) then
    raise exception 'No such account.' using errcode = 'P0002';
  end if;
  select coalesce(jsonb_agg(row_json order by joined_at desc, squad_id), '[]'::jsonb)
    into result
  from (
    select m.joined_at, s.id as squad_id, jsonb_build_object(
      'id', s.id,
      'name', s.name,
      'owner_id', s.owner_id,
      'owner_name', coalesce(public.arena_display_name(s.owner_id), 'Learner'),
      'invite_code', s.invite_code,
      'share_url', 'https://brainoclock.onrender.com/join.html?squad=' || s.invite_code,
      'ranking_stats', to_jsonb(s.ranking_stats),
      'your_role', m.role,
      'is_owner', s.owner_id = actor,
      'is_admin', exists (select 1 from public.profiles p
                          where p.id = actor and p.role = 'admin'),
      'member_count', (select count(*) from public.squad_members x where x.squad_id = s.id),
      'pending_count', case when s.owner_id = actor then (
        select count(*) from public.squad_challenges c
        where c.squad_id = s.id and c.status = 'pending' and c.deadline > now()
      ) else 0 end,
      'open_challenges', (
        select count(*) from public.squad_challenges c
        where c.squad_id = s.id and c.status = 'open' and c.deadline > now()),
      'unread_notices', (
        select count(*) from public.squad_notices n
        where n.squad_id = s.id and n.user_id = actor and n.read_at is null),
      'created_at', s.created_at,
      'updated_at', s.updated_at
    ) as row_json
    from public.squad_members m
    join public.squads s on s.id = m.squad_id
    where m.user_id = actor
  ) rows;
  return jsonb_build_object('squads', result);
end $$;

-- Leaving removes the member's chat messages too.
create or replace function public.arena_leave_squad(actor uuid, squad_id uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  target public.squads%rowtype;
  next_owner uuid;
begin
  select * into target from public.squads where id = squad_id for update;
  if not found then
    raise exception 'No such squad.' using errcode = 'P0002';
  end if;
  if not exists (select 1 from public.squad_members
                 where public.squad_members.squad_id = arena_leave_squad.squad_id and user_id = actor) then
    raise exception 'You are not in this squad.' using errcode = '42501';
  end if;

  if target.owner_id = actor then
    select m.user_id into next_owner
      from public.squad_members m
      where m.squad_id = arena_leave_squad.squad_id and m.user_id <> actor
      order by m.joined_at, m.user_id
      limit 1;
    if next_owner is null then
      delete from public.squads where id = squad_id;
      return jsonb_build_object('left', true, 'deleted', true);
    end if;
    update public.squad_members set role = 'member'
      where public.squad_members.squad_id = arena_leave_squad.squad_id and user_id = actor;
    update public.squad_members set role = 'owner'
      where public.squad_members.squad_id = arena_leave_squad.squad_id and user_id = next_owner;
    update public.squads set owner_id = next_owner where id = squad_id;
  end if;

  delete from public.squad_challenge_plays p
    using public.squad_challenges c
    where p.challenge_id = c.id and c.squad_id = arena_leave_squad.squad_id and p.user_id = actor;
  delete from public.squad_notices
    where public.squad_notices.squad_id = arena_leave_squad.squad_id and user_id = actor;
  delete from public.squad_messages
    where public.squad_messages.squad_id = arena_leave_squad.squad_id and user_id = actor;
  delete from public.squad_members
    where public.squad_members.squad_id = arena_leave_squad.squad_id and user_id = actor;
  return jsonb_build_object(
    'left', true,
    'deleted', false,
    'new_owner_id', next_owner
  );
end $$;

-- ------------------------------------------------------------- squad chat
create table if not exists public.squad_messages (
  id         uuid primary key default gen_random_uuid(),
  squad_id   uuid not null references public.squads (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  body       text not null check (char_length(btrim(body)) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index if not exists squad_messages_squad_idx
  on public.squad_messages (squad_id, created_at desc, id desc);
create index if not exists squad_messages_user_idx
  on public.squad_messages (user_id, created_at desc);

create function public.arena_squad_message_json(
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
    'can_delete', can_delete
  );
$$;
revoke all on function public.arena_squad_message_json(public.squad_messages, uuid, boolean)
  from public, anon, authenticated;
grant execute on function public.arena_squad_message_json(public.squad_messages, uuid, boolean)
  to service_role;

-- Member-only chat list. Returns the newest messages in ascending order;
-- pass before for older pages.
create function public.arena_list_squad_messages(
  actor uuid,
  squad_id uuid,
  before timestamptz default null,
  max_rows integer default 50
) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  target public.squads%rowtype;
  result jsonb;
  can_delete boolean;
begin
  select * into target from public.squads where id = squad_id;
  if not found then
    raise exception 'No such squad.' using errcode = 'P0002';
  end if;
  if not exists (select 1 from public.squad_members
                 where public.squad_members.squad_id =
                     arena_list_squad_messages.squad_id
                   and public.squad_members.user_id =
                     arena_list_squad_messages.actor) then
    raise exception 'You are not in this squad.' using errcode = '42501';
  end if;
  can_delete := target.owner_id = arena_list_squad_messages.actor
    or exists (select 1 from public.profiles
               where id = arena_list_squad_messages.actor and role = 'admin');
  select coalesce(jsonb_agg(
      public.arena_squad_message_json(m, arena_list_squad_messages.actor, can_delete)
      order by m.created_at asc, m.id asc), '[]'::jsonb)
    into result
  from (
    select * from public.squad_messages
    where public.squad_messages.squad_id = arena_list_squad_messages.squad_id
      and (arena_list_squad_messages.before is null
           or public.squad_messages.created_at < arena_list_squad_messages.before)
    order by created_at desc, id desc
    limit least(greatest(coalesce(arena_list_squad_messages.max_rows, 50), 1), 100)
  ) m;
  return jsonb_build_object('messages', result,
                            'squad_id', arena_list_squad_messages.squad_id);
end $$;
revoke all on function public.arena_list_squad_messages(uuid, uuid, timestamptz, integer)
  from public, anon, authenticated;
grant execute on function public.arena_list_squad_messages(uuid, uuid, timestamptz, integer)
  to service_role;

-- Member-only send. Plain text up to 1000 characters.
create function public.arena_send_squad_message(
  actor uuid, squad_id uuid, body text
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
  insert into public.squad_messages (squad_id, user_id, body)
  values (arena_send_squad_message.squad_id,
          arena_send_squad_message.actor, clean)
  returning * into saved;
  can_delete := target.owner_id = arena_send_squad_message.actor
    or exists (select 1 from public.profiles
               where id = arena_send_squad_message.actor and role = 'admin');
  return jsonb_build_object(
    'message', public.arena_squad_message_json(
      saved, arena_send_squad_message.actor, can_delete)
  );
end $$;
revoke all on function public.arena_send_squad_message(uuid, uuid, text)
  from public, anon, authenticated;
grant execute on function public.arena_send_squad_message(uuid, uuid, text)
  to service_role;

-- Squad owner or app admin deletes a chat message.
create function public.arena_delete_squad_message(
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
  if target.owner_id <> actor
     and not exists (select 1 from public.profiles where id = actor and role = 'admin') then
    raise exception 'Only the squad owner can delete messages.' using errcode = '42501';
  end if;
  delete from public.squad_messages where id = message_id;
  return jsonb_build_object('deleted', true, 'id', message_id, 'squad_id', saved.squad_id);
end $$;
revoke all on function public.arena_delete_squad_message(uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.arena_delete_squad_message(uuid, uuid)
  to service_role;

-- Owner or app admin removes a member (never the owner). Their challenge
-- results, notices and chat messages in the squad are cleaned up.
create function public.arena_remove_squad_member(
  actor uuid, squad_id uuid, member_id uuid
) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  target public.squads%rowtype;
  member public.squad_members%rowtype;
  actor_admin boolean;
begin
  select * into target from public.squads where id = squad_id for update;
  if not found then
    raise exception 'No such squad.' using errcode = 'P0002';
  end if;
  select * into member from public.squad_members
    where public.squad_members.squad_id = arena_remove_squad_member.squad_id
      and public.squad_members.user_id = arena_remove_squad_member.member_id;
  if not found then
    raise exception 'That person is not in this squad.' using errcode = 'P0002';
  end if;
  actor_admin := exists (select 1 from public.profiles
                         where id = arena_remove_squad_member.actor and role = 'admin');
  if target.owner_id <> arena_remove_squad_member.actor and not actor_admin then
    raise exception 'Only the squad owner can remove members.' using errcode = '42501';
  end if;
  if member.user_id = target.owner_id or member.role = 'owner' then
    raise exception 'The owner cannot be removed.' using errcode = '23514';
  end if;
  delete from public.squad_challenge_plays p
    using public.squad_challenges c
    where p.challenge_id = c.id
      and c.squad_id = arena_remove_squad_member.squad_id
      and p.user_id = arena_remove_squad_member.member_id;
  delete from public.squad_notices
    where public.squad_notices.squad_id = arena_remove_squad_member.squad_id
      and public.squad_notices.user_id = arena_remove_squad_member.member_id;
  delete from public.squad_messages
    where public.squad_messages.squad_id = arena_remove_squad_member.squad_id
      and public.squad_messages.user_id = arena_remove_squad_member.member_id;
  delete from public.squad_members
    where public.squad_members.squad_id = arena_remove_squad_member.squad_id
      and public.squad_members.user_id = arena_remove_squad_member.member_id;
  return jsonb_build_object('removed', true,
                            'user_id', arena_remove_squad_member.member_id);
end $$;
revoke all on function public.arena_remove_squad_member(uuid, uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.arena_remove_squad_member(uuid, uuid, uuid)
  to service_role;

-- ------------------------------------------------------------- RLS & grants
alter table public.squad_messages enable row level security;
revoke all on public.squad_messages from public, anon, authenticated;
grant select, insert, update, delete on public.squad_messages to service_role;
