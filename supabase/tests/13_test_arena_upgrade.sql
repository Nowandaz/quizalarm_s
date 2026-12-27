-- Arena upgrade (0031): usernames, named rooms, rematch, review/history,
-- squad chat, member removal and the finished-room expiry setting.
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

-- --------------------------------------------------------------- fixtures
insert into auth.users (id, email, raw_user_meta_data) values
  ('e0000000-0000-0000-0000-0000000000a1', 'up-host@x.test',
   '{"full_name":"Host One","username":"Host_1"}'),
  ('e0000000-0000-0000-0000-0000000000a2', 'up-guest@x.test',
   '{"full_name":"Guest Two"}'),
  ('e0000000-0000-0000-0000-0000000000a3', 'up-admin@x.test',
   '{"full_name":"Admin Three","username":"Admin_3"}'),
  ('e0000000-0000-0000-0000-0000000000a4', 'up-out@x.test',
   '{"full_name":"Outsider Four"}'),
  ('e0000000-0000-0000-0000-0000000000a5', 'up-extra@x.test',
   '{"full_name":"Extra Five","username":"Extra_5"}');
insert into public.units (id, name) values ('up-unit', 'Upgrade Unit');
insert into public.topics (id, unit_id, name, access) values
  ('up-guest', 'up-unit', 'Upgrade Guest', 'guest');
insert into public.questions
  (id, topic_id, type, text, options, answer, alt_answers, explanation) values
  ('up-q1', 'up-guest', 'saq', 'Upgrade question one?', '[]',
   'Adrenaline', '["Epinephrine"]', 'Reverses it.'),
  ('up-q2', 'up-guest', 'mcq', 'Upgrade question two?',
   '["Atenolol","Atropine","Digoxin","Heparin","Aspirin"]',
   'Atenolol', '[]', 'Blocks beta-1.');

select pg_temp.expect(
  (select username = 'Host_1' from public.profiles
     where id = 'e0000000-0000-0000-0000-0000000000a1'),
  'sign-up metadata stores the chosen username on the profile');
select pg_temp.refused(
  $sql$insert into auth.users (id, email, raw_user_meta_data) values
      ('e0000000-0000-0000-0000-0000000000b1', 'dup@x.test',
       '{"full_name":"Dup","username":"host_1"}')$sql$,
  'already taken', 'usernames are unique ignoring letter case at sign-up');
select pg_temp.refused(
  $sql$insert into auth.users (id, email, raw_user_meta_data) values
      ('e0000000-0000-0000-0000-0000000000b2', 'bad@x.test',
       '{"full_name":"Bad","username":"ab"}')$sql$,
  '3 to 20', 'a bad username is refused at sign-up');

set role service_role;

-- Changing a username through the server function.
select pg_temp.refused(
  $sql$select public.arena_set_username(
      'e0000000-0000-0000-0000-0000000000a2', 'HOST_1')$sql$,
  'already taken', 'changing to an existing username is refused ignoring case');
select pg_temp.refused(
  $sql$select public.arena_set_username(
      'e0000000-0000-0000-0000-0000000000a2', 'bad name')$sql$,
  '3 to 20', 'a username with invalid characters is refused');
select pg_temp.refused(
  $sql$select public.arena_set_username(
      'e0000000-0000-0000-0000-0000000000b9', 'nobody_9')$sql$,
  'No such account', 'a missing account cannot set a username');
select public.arena_set_username(
  'e0000000-0000-0000-0000-0000000000a2', '  Guest_Two  ') as u2 \gset
select pg_temp.expect(
  (:'u2'::jsonb->>'username') = 'Guest_Two'
  and (select username = 'Guest_Two' from public.profiles
       where id = 'e0000000-0000-0000-0000-0000000000a2'),
  'a user can claim a username and it is stored trimmed');

-- Display names show first, then usernames, then the original Learner fallback.
reset role;
update public.profiles set display_name = ''
  where id = 'e0000000-0000-0000-0000-0000000000a5';
set role service_role;
select pg_temp.expect(
  public.arena_display_name('e0000000-0000-0000-0000-0000000000a5') = 'Extra_5'
  and public.arena_display_name('e0000000-0000-0000-0000-0000000000a1') = 'Host One',
  'display names show first and fall back to usernames');

-- Settings and admin account listing.
select pg_temp.expect(
  (public.arena_status('e0000000-0000-0000-0000-0000000000a1')
     ->> 'username') = 'Host_1'
  and (public.arena_status('e0000000-0000-0000-0000-0000000000a1')
     ->> 'finished_room_hours')::int = 24,
  'status exposes the username and finished-room expiry window');

reset role;
update public.profiles set role = 'owner'
  where id = 'e0000000-0000-0000-0000-0000000000a1';
select set_config('request.jwt.claim.sub',
  'e0000000-0000-0000-0000-0000000000a1', false);
set role authenticated;
select pg_temp.expect(
  (select count(*) from public.admin_list_users('host_1')) = 1
  and (select username = 'Host_1' from public.admin_list_users('Host One')),
  'the owner can find an account by username and sees it in the list');
reset role;
select set_config('request.jwt.claim.sub',
  'e0000000-0000-0000-0000-0000000000a2', false);
set role authenticated;
select pg_temp.refused($$select * from public.admin_list_users()$$,
  'Owner only', 'an ordinary user still cannot list accounts');
reset role;
select set_config('request.jwt.claim.sub', '', false);
set role service_role;

-- ------------------------------------------------------------- live rooms
select pg_temp.refused(
  $sql$select public.arena_create_room(
      'e0000000-0000-0000-0000-0000000000a1', array['up-guest'], null,
      2, 30, 'each', '   ')$sql$,
  'room a name', 'a room needs a non-blank name');
select pg_temp.refused(
  $sql$select public.arena_create_room(
      'e0000000-0000-0000-0000-0000000000a1', array['up-guest'], null,
      2, 30, 'each', repeat('a', 61))$sql$,
  'room a name', 'a room name is capped at 60 characters');

update public.profiles set plan = 'premium', plan_expires_at = now() + interval '7 days'
  where id = 'e0000000-0000-0000-0000-0000000000a1';
select public.arena_create_room(
  'e0000000-0000-0000-0000-0000000000a1', array['up-guest'], null,
  2, 30, 'each', 'Friday Quiz') as created \gset
select (:'created'::jsonb->'room'->>'id') as rid,
       (:'created'::jsonb->'room'->>'code') as rcode \gset
select pg_temp.expect(
  (:'created'::jsonb->'room'->>'name') = 'Friday Quiz'
  and (:'created'::jsonb->'room'->>'share_url') =
      'https://brainoclock.onrender.com/join.html?room=' || :'rcode',
  'a created room returns its name and shareable link');
select pg_temp.refused(
  format($q$select public.arena_start_room(
      'e0000000-0000-0000-0000-0000000000a1', %L::uuid)$q$, :'rid'),
  'At least 2 players', 'the host alone cannot start a live game');

select public.arena_join_room(
  'e0000000-0000-0000-0000-0000000000a2', :'rcode') as joined \gset
select public.arena_start_room(
  'e0000000-0000-0000-0000-0000000000a1', :'rid'::uuid) as started \gset
select pg_temp.expect(
  (:'started'::jsonb->'room'->>'status') = 'playing'
  and (:'started'::jsonb->'room'->>'current_index')::int = 0
  and (:'started'::jsonb->'room'->>'starts_at') is not null
  and (:'started'::jsonb->'question') = 'null'::jsonb,
  'starting a room first shows a get-ready countdown with no question');
select pg_temp.refused(
  format($q$select public.arena_room_answer_key(%L::uuid, %L::uuid, null)$q$,
    'e0000000-0000-0000-0000-0000000000a1', :'rid'),
  'unavailable', 'no answer key is handed out during the get-ready countdown');

-- Simulate the five-second countdown passing.
reset role;
select set_config('request.jwt.claim.sub', '', false);
update public.arena_rooms set starts_at = now() - interval '1 second'
  where id = :'rid'::uuid;
set role service_role;
select public.arena_get_room(
  'e0000000-0000-0000-0000-0000000000a1', :'rid'::uuid) as live1 \gset
select pg_temp.expect(
  (:'live1'::jsonb->'room'->>'current_index')::int = 1
  and (:'live1'::jsonb->'question'->>'id') is not null,
  'the first question loads only after the countdown ends');

select public.arena_room_answer_key(
  'e0000000-0000-0000-0000-0000000000a1', :'rid'::uuid, null) as k1 \gset
select pg_temp.expect(
  (:'k1'::jsonb->>'question_id') = (:'live1'::jsonb->'question'->>'id'),
  'the host receives the first live question key');
select public.arena_answer_room_question(
  'e0000000-0000-0000-0000-0000000000a1', :'rid'::uuid,
  :'k1'::jsonb->>'question_id', :'k1'::jsonb->>'answer', true,
  'f0000000-0000-0000-0000-000000000001') as a1q1 \gset
select pg_temp.expect(
  (select status = 'playing' and current_index = 1 and question_started_at is not null
     from public.arena_rooms where id = :'rid'::uuid),
  'one player answering does not advance the live question');

select public.arena_room_answer_key(
  'e0000000-0000-0000-0000-0000000000a2', :'rid'::uuid, null) as k2 \gset
select pg_temp.expect(
  (:'k2'::jsonb->>'question_id') = (:'k1'::jsonb->>'question_id'),
  'the second player gets the same live question');
select public.arena_answer_room_question(
  'e0000000-0000-0000-0000-0000000000a2', :'rid'::uuid,
  :'k2'::jsonb->>'question_id', 'wrong', false,
  'f0000000-0000-0000-0000-000000000002') as a2q1 \gset
select pg_temp.expect(
  (select status = 'playing' and current_index = 1
     from public.arena_rooms where id = :'rid'::uuid),
  'when every active player has answered, the reveal is held for five seconds');

-- Simulate five seconds passing since the latest answer.
reset role;
select set_config('request.jwt.claim.sub', '', false);
update public.arena_room_answers
  set answered_at = now() - interval '6 seconds'
  where room_id = :'rid'::uuid;
set role service_role;
select public.arena_room_answer_key(
  'e0000000-0000-0000-0000-0000000000a1', :'rid'::uuid, null) as k3 \gset
select pg_temp.expect(
  (select status = 'playing' and current_index = 2
     from public.arena_rooms where id = :'rid'::uuid)
  and (:'k3'::jsonb->>'question_id') is not null
  and (:'k3'::jsonb->>'question_id') <> (:'k1'::jsonb->>'question_id'),
  'after the five-second reveal hold the next question becomes live');
select public.arena_answer_room_question(
  'e0000000-0000-0000-0000-0000000000a1', :'rid'::uuid,
  :'k3'::jsonb->>'question_id', :'k3'::jsonb->>'answer', true,
  'f0000000-0000-0000-0000-000000000003') as a1q2 \gset
select public.arena_room_answer_key(
  'e0000000-0000-0000-0000-0000000000a2', :'rid'::uuid, null) as k4 \gset
select pg_temp.expect(
  (:'k4'::jsonb->>'question_id') = (:'k3'::jsonb->>'question_id'),
  'both players see the same second question');
select public.arena_answer_room_question(
  'e0000000-0000-0000-0000-0000000000a2', :'rid'::uuid,
  :'k4'::jsonb->>'question_id', :'k4'::jsonb->>'answer', true,
  'f0000000-0000-0000-0000-000000000004') as a2q2 \gset
select pg_temp.expect(
  (select status = 'playing' and current_index = 2
     from public.arena_rooms where id = :'rid'::uuid),
  'answering the final question holds the result for five seconds');
reset role;
select set_config('request.jwt.claim.sub', '', false);
update public.arena_room_answers
  set answered_at = now() - interval '6 seconds'
  where room_id = :'rid'::uuid;
set role service_role;
select public.arena_get_room(
  'e0000000-0000-0000-0000-0000000000a1', :'rid'::uuid) as finished_room \gset
select pg_temp.expect(
  (:'finished_room'::jsonb->'room'->>'status') = 'finished'
  and (select status = 'finished' and finished_at is not null
         from public.arena_rooms where id = :'rid'::uuid),
  'once the reveal hold ends the finished room is posted');

-- Review and history after a live room.
select public.arena_room_review(
  'e0000000-0000-0000-0000-0000000000a1', :'rid'::uuid) as review \gset
select pg_temp.expect(
  jsonb_array_length(:'review'::jsonb->'questions') = 2
  and (:'review'::jsonb->'questions'->0->>'correct_answer') = (:'k1'::jsonb->>'answer')
  and (:'review'::jsonb->'questions'->0->'your_answer'->>'correct')::boolean is true
  and (:'review'::jsonb->'questions'->1->'your_answer'->>'correct')::boolean is true,
  'room review lists questions, the user''s answers and correct answers');
select pg_temp.refused(
  format($q$select public.arena_room_review(%L::uuid, %L::uuid)$q$,
    'e0000000-0000-0000-0000-0000000000a4', :'rid'),
  'not in this room', 'a non-member cannot review a room');
select public.arena_history(
  'e0000000-0000-0000-0000-0000000000a1') as hist \gset
select pg_temp.expect(
  exists (select 1 from jsonb_array_elements(:'hist'::jsonb->'rooms') r
          where r->>'id' = :'rid' and (r->>'can_review')::boolean
            and r->>'name' = 'Friday Quiz')
  and :'hist'::jsonb::text not like '%@%',
  'Arena history lists the finished room for the Reports review');

-- Rematch keeps the room and code, resets players and uses fresh setup.
select pg_temp.refused(
  format($q$select public.arena_rematch_room(%L::uuid, %L::uuid,
      array['up-guest'], null, 1, 15, 'end')$q$,
    'e0000000-0000-0000-0000-0000000000a2', :'rid'),
  'Only the host', 'only the host can start a rematch');
select public.arena_rematch_room(
  'e0000000-0000-0000-0000-0000000000a1', :'rid'::uuid,
  array['up-guest'], null, 1, 15, 'end') as rematch \gset
select pg_temp.expect(
  (:'rematch'::jsonb->'room'->>'id') = :'rid'
  and (:'rematch'::jsonb->'room'->>'code') = :'rcode'
  and (:'rematch'::jsonb->'room'->>'name') = 'Friday Quiz'
  and (:'rematch'::jsonb->'room'->>'status') = 'playing'
  and (:'rematch'::jsonb->'room'->>'question_count')::int = 1
  and (:'rematch'::jsonb->'room'->>'seconds_per_question')::int = 15
  and (:'rematch'::jsonb->'room'->>'reveal_mode') = 'end'
  and (:'rematch'::jsonb->'room'->>'attempt')::int = 2
  and (:'rematch'::jsonb->'room'->>'current_index')::int = 0
  and (:'rematch'::jsonb->'room'->>'starts_at') is not null
  and (:'rematch'::jsonb->'question') = 'null'::jsonb
  and (select count(*) = 2 from public.arena_room_players
       where room_id = :'rid'::uuid)
  and (select count(*) = 2 from public.arena_room_players
       where room_id = :'rid'::uuid and score = 0 and answered_count = 0)
  and not exists (select 1 from public.arena_room_answers
                  where room_id = :'rid'::uuid)
  and (select count(*) = 1 from public.arena_room_questions
       where room_id = :'rid'::uuid)
  and (select count(*) = 1 from public.arena_room_attempts
       where room_id = :'rid'::uuid and attempt = 1 and code = :'rcode')
  and (select count(*) = 2 from public.arena_room_attempt_players ap
       join public.arena_room_attempts a on a.id = ap.attempt_id
       where a.room_id = :'rid'::uuid and ap.score > 0)
  and (select count(*) = 2 from public.arena_room_attempt_questions aq
       join public.arena_room_attempts a on a.id = aq.attempt_id
       where a.room_id = :'rid'::uuid)
  and (select count(*) = 4 from public.arena_room_attempt_answers aa
       join public.arena_room_attempts a on a.id = aa.attempt_id
       where a.room_id = :'rid'::uuid),
  'a rematch stays in the same room/code, archives the attempt, resets players and starts a countdown');

select id as old_attempt from public.arena_room_attempts
  where room_id = :'rid'::uuid and attempt = 1 \gset
select public.arena_history(
  'e0000000-0000-0000-0000-0000000000a1') as hist2 \gset
select pg_temp.expect(
  exists (select 1 from jsonb_array_elements(:'hist2'::jsonb->'rooms') r
          where r->>'room_id' = :'rid' and (r->>'attempt')::int = 1
            and r->>'id' = :'old_attempt' and r->>'attempt_id' = :'old_attempt'
            and (r->>'can_review')::boolean and (r->>'your_score')::int > 0)
  and exists (select 1 from jsonb_array_elements(:'hist2'::jsonb->'rooms') r
          where r->>'room_id' = :'rid' and (r->>'attempt')::int = 2
            and r->>'id' = :'rid' and r->>'attempt_id' is null
            and not (r->>'can_review')::boolean),
  'history lists the archived attempt and the live rematch separately');

select public.arena_room_review(
  'e0000000-0000-0000-0000-0000000000a1', :'rid'::uuid,
  :'old_attempt'::uuid) as old_review \gset
select pg_temp.expect(
  jsonb_array_length(:'old_review'::jsonb->'questions') = 2
  and (:'old_review'::jsonb->'room'->>'id') = :'rid'
  and (:'old_review'::jsonb->'room'->>'attempt_id') = :'old_attempt'
  and (:'old_review'::jsonb->'room'->>'attempt')::int = 1
  and (:'old_review'::jsonb->'questions'->0->'your_answer'->>'correct')::boolean is true
  and (:'old_review'::jsonb->'questions'->1->'your_answer'->>'correct')::boolean is true,
  'the archived attempt stays reviewable with its answers');
select public.arena_room_review(
  'e0000000-0000-0000-0000-0000000000a1', :'old_attempt'::uuid) as old_by_id \gset
select pg_temp.expect(
  jsonb_array_length(:'old_by_id'::jsonb->'questions') = 2
  and (:'old_by_id'::jsonb->'room'->>'id') = :'rid'
  and (:'old_by_id'::jsonb->'room'->>'attempt_id') = :'old_attempt',
  'passing the archived attempt id as the room also reviews it');
select pg_temp.refused(
  format($q$select public.arena_room_review(%L::uuid, %L::uuid, %L::uuid)$q$,
    'e0000000-0000-0000-0000-0000000000a4', :'rid', :'old_attempt'),
  'not in this room', 'a non-member cannot review the archived attempt');
select pg_temp.refused(
  format($q$select public.arena_room_review(%L::uuid, %L::uuid)$q$,
    'e0000000-0000-0000-0000-0000000000a1', :'rid'),
  'Finish the game', 'an unplayed rematch is not reviewable yet');

-- Finishing the rematch and rematching again archives the second attempt.
reset role;
select set_config('request.jwt.claim.sub', '', false);
update public.arena_rooms
  set status = 'finished', current_index = 1, finished_at = now()
  where id = :'rid'::uuid;
set role service_role;
select public.arena_rematch_room(
  'e0000000-0000-0000-0000-0000000000a1', :'rid'::uuid,
  array['up-guest'], null, 2, 20, 'each') as rematch2 \gset
select pg_temp.expect(
  (:'rematch2'::jsonb->'room'->>'id') = :'rid'
  and (:'rematch2'::jsonb->'room'->>'attempt')::int = 3
  and (:'rematch2'::jsonb->'question') = 'null'::jsonb
  and (select count(*) = 2 from public.arena_room_attempts
       where room_id = :'rid'::uuid)
  and exists (select 1 from public.arena_room_attempts
              where room_id = :'rid'::uuid and attempt = 2
                and question_count = 1),
  'a second rematch archives attempt two and moves the room to attempt three');
select id as a2_archive from public.arena_room_attempts
  where room_id = :'rid'::uuid and attempt = 2 \gset
select public.arena_history(
  'e0000000-0000-0000-0000-0000000000a1') as hist3 \gset
select pg_temp.expect(
  (select count(*) = 3 from jsonb_array_elements(:'hist3'::jsonb->'rooms') r
   where r->>'room_id' = :'rid' and r->>'kind' = 'room')
  and (select count(*) = 2 from jsonb_array_elements(:'hist3'::jsonb->'rooms') r
   where r->>'room_id' = :'rid' and (r->>'attempt')::int in (1, 2)
     and r->>'id' <> :'rid' and (r->>'can_review')::boolean),
  'history keeps every archived attempt beside the live room');
select public.arena_room_review(
  'e0000000-0000-0000-0000-0000000000a1', :'rid'::uuid,
  :'a2_archive'::uuid) as archived_review \gset
select pg_temp.expect(
  jsonb_array_length(:'archived_review'::jsonb->'questions') = 1
  and (:'archived_review'::jsonb->'room'->>'attempt')::int = 2
  and (:'archived_review'::jsonb->'room'->>'attempt_id') = :'a2_archive',
  'the second archived attempt has its own review');
select pg_temp.refused(
  format($q$select public.arena_room_review(%L::uuid, %L::uuid)$q$,
    'e0000000-0000-0000-0000-0000000000a1', :'rid'),
  'Finish the game', 'the live rematch is not reviewable while it is still playing');

-- ------------------------------------------------ lobby room edit
select public.arena_create_room(
  'e0000000-0000-0000-0000-0000000000a1', array['up-guest'], null,
  1, 30, 'each', 'Before Edit') as edit_room \gset
select (:'edit_room'::jsonb->'room'->>'id') as edit_id,
       (:'edit_room'::jsonb->'room'->>'code') as edit_code \gset
select public.arena_join_room(
  'e0000000-0000-0000-0000-0000000000a2', :'edit_code') as edit_joined \gset
select pg_temp.refused(
  format($q$select public.arena_update_room(%L::uuid, %L::uuid,
      array['up-guest'], null, 2, 20, 'end', 'Nope')$q$,
    'e0000000-0000-0000-0000-0000000000a2', :'edit_id'),
  'Only the host', 'only the host can edit lobby settings');
select pg_temp.refused(
  format($q$select public.arena_update_room(%L::uuid, %L::uuid,
      array['up-guest'], null, 1, 1, 'each', 'Nope')$q$,
    'e0000000-0000-0000-0000-0000000000a1', :'edit_id'),
  'seconds per question', 'lobby edits follow the server timing range');
select pg_temp.refused(
  format($q$select public.arena_update_room(%L::uuid, %L::uuid,
      array['not-a-topic'], null, 1, 30, 'each', null)$q$,
    'e0000000-0000-0000-0000-0000000000a1', :'edit_id'),
  'not available', 'lobby edits refuse unknown topics');
select public.arena_update_room(
  'e0000000-0000-0000-0000-0000000000a1', :'edit_id'::uuid,
  array['up-guest'], null, 2, 20, 'end', 'After Edit') as edited \gset
select pg_temp.expect(
  (:'edited'::jsonb->'room'->>'id') = :'edit_id'
  and (:'edited'::jsonb->'room'->>'code') = :'edit_code'
  and (:'edited'::jsonb->'room'->>'share_url') =
      'https://brainoclock.onrender.com/join.html?room=' || :'edit_code'
  and (:'edited'::jsonb->'room'->>'name') = 'After Edit'
  and (:'edited'::jsonb->'room'->>'status') = 'lobby'
  and (:'edited'::jsonb->'room'->>'question_count')::int = 2
  and (:'edited'::jsonb->'room'->>'seconds_per_question')::int = 20
  and (:'edited'::jsonb->'room'->>'reveal_mode') = 'end'
  and ((:'edited'::jsonb->'room'->'topics') ? 'up-guest')
  and jsonb_array_length(:'edited'::jsonb->'players') = 2
  and (select count(*) = 2 from public.arena_room_questions
       where room_id = :'edit_id'::uuid)
  and (select count(*) = 2 from public.arena_room_players
       where room_id = :'edit_id'::uuid and score = 0),
  'the host can edit a lobby room while keeping its id, code, link and players');
select public.arena_update_room(
  'e0000000-0000-0000-0000-0000000000a1', :'edit_id'::uuid,
  array['up-guest'], null, 1, 25, 'each', null) as edited2 \gset
select pg_temp.expect(
  (:'edited2'::jsonb->'room'->>'name') = 'After Edit'
  and (:'edited2'::jsonb->'room'->>'question_count')::int = 1
  and (:'edited2'::jsonb->'room'->>'seconds_per_question')::int = 25
  and (:'edited2'::jsonb->'room'->>'reveal_mode') = 'each'
  and (select count(*) = 1 from public.arena_room_questions
       where room_id = :'edit_id'::uuid),
  'omitting the name keeps it and the questions are rebuilt');
select public.arena_start_room(
  'e0000000-0000-0000-0000-0000000000a1', :'edit_id'::uuid) as edit_started \gset
select pg_temp.refused(
  format($q$select public.arena_update_room(%L::uuid, %L::uuid,
      array['up-guest'], null, 1, 30, 'each', 'Too Late')$q$,
    'e0000000-0000-0000-0000-0000000000a1', :'edit_id'),
  'lobby', 'lobby settings cannot be changed after the room starts');

-- A finished room with only one active player cannot be rematched.
select public.arena_create_room(
  'e0000000-0000-0000-0000-0000000000a1', array['up-guest'], null,
  1, 30, 'each', 'Solo Finish') as solo \gset
select (:'solo'::jsonb->'room'->>'id') as solo_id \gset
reset role;
update public.arena_rooms
  set status = 'finished', started_at = now(), finished_at = now()
  where id = :'solo_id'::uuid;
set role service_role;
select pg_temp.refused(
  format($q$select public.arena_rematch_room(
      'e0000000-0000-0000-0000-0000000000a1', %L::uuid,
      array['up-guest'], null, 1, 15, 'each')$q$, :'solo_id'),
  'At least 2 players', 'a rematch needs at least two active players');

-- ------------------------------------------------------- squad challenge
select public.arena_create_squad(
  'e0000000-0000-0000-0000-0000000000a1', 'Upgrade Squad', null,
  array['correct_answers']) as squad \gset
select (:'squad'::jsonb->'squad'->>'id') as sid,
       (:'squad'::jsonb->'squad'->>'invite_code') as scode \gset
select pg_temp.expect(
  (:'squad'::jsonb->'squad'->>'share_url') =
    'https://brainoclock.onrender.com/join.html?squad=' || :'scode',
  'a squad returns its shareable link');
select public.arena_join_squad(
  'e0000000-0000-0000-0000-0000000000a2', :'scode') as s2 \gset
select public.arena_join_squad(
  'e0000000-0000-0000-0000-0000000000a3', :'scode') as s3 \gset
select public.arena_join_squad(
  'e0000000-0000-0000-0000-0000000000a5', :'scode') as s5 \gset
update public.profiles set plan = 'premium', plan_expires_at = now() + interval '7 days'
  where id = 'e0000000-0000-0000-0000-0000000000a1';
select public.arena_propose_challenge(
  'e0000000-0000-0000-0000-0000000000a1', :'sid'::uuid,
  array['up-guest'], 2, now() + interval '1 day') as chal \gset
select (:'chal'::jsonb->>'id') as cid \gset
select public.arena_start_challenge_play(
  'e0000000-0000-0000-0000-0000000000a2', :'cid'::uuid) as play \gset
select public.arena_next_challenge_question(
  'e0000000-0000-0000-0000-0000000000a2', :'cid'::uuid) as nq1 \gset
select public.arena_answer_challenge_question(
  'e0000000-0000-0000-0000-0000000000a2', :'cid'::uuid,
  :'nq1'::jsonb->'question'->>'id',
  (select answer from public.questions
   where id = :'nq1'::jsonb->'question'->>'id'), true,
  'f0000000-0000-0000-0000-000000000011') as ca1 \gset
select public.arena_next_challenge_question(
  'e0000000-0000-0000-0000-0000000000a2', :'cid'::uuid) as nq2 \gset
select public.arena_answer_challenge_question(
  'e0000000-0000-0000-0000-0000000000a2', :'cid'::uuid,
  :'nq2'::jsonb->'question'->>'id',
  (select answer from public.questions
   where id = :'nq2'::jsonb->'question'->>'id'), true,
  'f0000000-0000-0000-0000-000000000012') as ca2 \gset
select pg_temp.expect(
  (:'ca2'::jsonb->>'finished')::boolean is true,
  'the challenge play finishes after its last question');
select public.arena_challenge_review(
  'e0000000-0000-0000-0000-0000000000a2', :'cid'::uuid) as creview \gset
select pg_temp.expect(
  jsonb_array_length(:'creview'::jsonb->'questions') = 2
  and (select count(*) = 2
       from jsonb_array_elements(:'creview'::jsonb->'questions') q
       where (q->'your_answer'->>'correct')::boolean is true
         and q->>'correct_answer' is not null
         and q->>'correct_answer' = q->'your_answer'->>'answer'),
  'challenge review lists questions, the user''s answers and correct answers');
select pg_temp.refused(
  format($q$select public.arena_challenge_review(%L::uuid, %L::uuid)$q$,
    'e0000000-0000-0000-0000-0000000000a3', :'cid'),
  'have not played', 'a member who did not play cannot review that play');
select public.arena_history(
  'e0000000-0000-0000-0000-0000000000a2') as chist \gset
select pg_temp.expect(
  exists (select 1 from jsonb_array_elements(:'chist'::jsonb->'challenges') r
          where r->>'challenge_id' = :'cid' and (r->>'can_review')::boolean
            and r->>'squad_name' = 'Upgrade Squad'),
  'Arena history lists finished squad challenge attempts');

-- ---------------------------------------------------------- squad chat
select pg_temp.refused(
  format($q$select public.arena_list_squad_messages(%L::uuid, %L::uuid)$q$,
    'e0000000-0000-0000-0000-0000000000a4', :'sid'),
  'not in this squad', 'a non-member cannot read squad chat');
select pg_temp.refused(
  format($q$select public.arena_send_squad_message(%L::uuid, %L::uuid, 'hi')$q$,
    'e0000000-0000-0000-0000-0000000000a4', :'sid'),
  'not in this squad', 'a non-member cannot send squad chat');
select pg_temp.refused(
  format($q$select public.arena_send_squad_message(%L::uuid, %L::uuid, '   ')$q$,
    'e0000000-0000-0000-0000-0000000000a1', :'sid'),
  'Type a message', 'empty chat messages are refused');
select pg_temp.refused(
  format($q$select public.arena_send_squad_message(%L::uuid, %L::uuid, %L)$q$,
    'e0000000-0000-0000-0000-0000000000a1', :'sid', repeat('x', 1001)),
  '1000 characters', 'chat messages are capped at 1000 characters');

select public.arena_send_squad_message(
  'e0000000-0000-0000-0000-0000000000a2', :'sid'::uuid,
  '  Anyone revising tonight?  ') as msg1 \gset
select (:'msg1'::jsonb->'message'->>'id') as mid1 \gset
select pg_temp.expect(
  (:'msg1'::jsonb->'message'->>'body') = 'Anyone revising tonight?'
  and (:'msg1'::jsonb->'message'->>'display_name') = 'Guest Two'
  and (:'msg1'::jsonb->'message'->>'is_you')::boolean is true
  and (:'msg1'::jsonb->'message'->>'can_delete')::boolean is true
  and (:'msg1'::jsonb->'message'->>'can_edit')::boolean is true,
  'a member sends plain text and gets the stored message back');
select public.arena_send_squad_message(
  'e0000000-0000-0000-0000-0000000000a2', :'sid'::uuid,
  'Still here before removal') as msg_clean \gset
select public.arena_send_squad_message(
  'e0000000-0000-0000-0000-0000000000a1', :'sid'::uuid,
  'Owner message') as msg_owner \gset
select (:'msg_owner'::jsonb->'message'->>'id') as mowner \gset
select public.arena_list_squad_messages(
  'e0000000-0000-0000-0000-0000000000a1', :'sid'::uuid, null, 50) as chat_owner \gset
select pg_temp.expect(
  jsonb_array_length(:'chat_owner'::jsonb->'messages') = 3
  and exists (
    select 1 from jsonb_array_elements(:'chat_owner'::jsonb->'messages') m
    where m->>'body' = 'Anyone revising tonight?'
      and (m->>'can_delete')::boolean is true
      and (m->>'is_you')::boolean is false)
  and not exists (
    select 1 from jsonb_array_elements(:'chat_owner'::jsonb->'messages') m
    where (m->>'can_delete')::boolean is not true),
  'chat lists all messages and marks the owner as able to delete');
select pg_temp.expect(
  exists (
    select 1 from jsonb_array_elements(
      public.arena_list_squad_messages(
        'e0000000-0000-0000-0000-0000000000a2', :'sid'::uuid, null, 50)
      ->'messages') m
    where m->>'body' = 'Anyone revising tonight?'
      and (m->>'can_delete')::boolean
      and (m->>'can_edit')::boolean)
  and not exists (
    select 1 from jsonb_array_elements(
      public.arena_list_squad_messages(
        'e0000000-0000-0000-0000-0000000000a2', :'sid'::uuid, null, 50)
      ->'messages') m
    where m->>'body' = 'Owner message'
      and ((m->>'can_delete')::boolean or (m->>'can_edit')::boolean)),
  'a regular member can delete or edit only their own chat messages');

select pg_temp.refused(
  format($q$select public.arena_delete_squad_message(%L::uuid, %L::uuid)$q$,
    'e0000000-0000-0000-0000-0000000000a2', :'mowner'),
  'Only the squad owner', 'a member cannot delete another member''s chat message');
select pg_temp.expect(
  (public.arena_delete_squad_message(
    'e0000000-0000-0000-0000-0000000000a1', :'mid1'::uuid)->>'deleted')::boolean,
  'the squad owner can delete a chat message');

-- App admin (promoted after non-member checks) can delete chat too.
reset role;
update public.profiles set role = 'admin'
  where id = 'e0000000-0000-0000-0000-0000000000a3';
set role service_role;
select public.arena_send_squad_message(
  'e0000000-0000-0000-0000-0000000000a1', :'sid'::uuid,
  'Admin will clean this') as msg_admin \gset
select pg_temp.expect(
  (public.arena_delete_squad_message(
    'e0000000-0000-0000-0000-0000000000a3',
    (:'msg_admin'::jsonb->'message'->>'id')::uuid)->>'deleted')::boolean,
  'an app admin can delete a squad chat message');

-- ------------------------------------------------------- member removal
select pg_temp.refused(
  format($q$select public.arena_remove_squad_member(
      'e0000000-0000-0000-0000-0000000000a5', %L::uuid, %L::uuid)$q$,
    :'sid', 'e0000000-0000-0000-0000-0000000000a2'),
  'Only the squad owner', 'a regular member cannot remove someone from the squad');
select pg_temp.refused(
  format($q$select public.arena_remove_squad_member(
      'e0000000-0000-0000-0000-0000000000a1', %L::uuid, %L::uuid)$q$,
    :'sid', 'e0000000-0000-0000-0000-0000000000a1'),
  'owner cannot be removed', 'the squad owner cannot be removed');
select pg_temp.expect(
  (public.arena_remove_squad_member(
    'e0000000-0000-0000-0000-0000000000a1', :'sid'::uuid,
    'e0000000-0000-0000-0000-0000000000a2'::uuid)->>'removed')::boolean,
  'the squad owner can remove a member');
select pg_temp.expect(
  not exists (select 1 from public.squad_members
              where squad_id = :'sid'::uuid
                and user_id = 'e0000000-0000-0000-0000-0000000000a2')
  and not exists (select 1 from public.squad_challenge_plays
                  where user_id = 'e0000000-0000-0000-0000-0000000000a2')
  and not exists (select 1 from public.squad_messages
                  where squad_id = :'sid'::uuid
                    and user_id = 'e0000000-0000-0000-0000-0000000000a2')
  and (select count(*) = 3 from public.squad_members
       where squad_id = :'sid'::uuid),
  'removing a member clears their plays and chat and keeps everyone else');
select pg_temp.expect(
  (public.arena_remove_squad_member(
    'e0000000-0000-0000-0000-0000000000a3', :'sid'::uuid,
    'e0000000-0000-0000-0000-0000000000a5'::uuid)->>'removed')::boolean,
  'an app admin can remove a squad member');

-- ------------------------------------------- configurable expiry in cleanup
reset role;
update public.app_config set value = '48' where key = 'arena_finished_room_hours';
set role service_role;
select pg_temp.expect(
  (public.arena_status('e0000000-0000-0000-0000-0000000000a1')
     ->> 'finished_room_hours')::int = 48,
  'the finished-room expiry setting is configurable');
reset role;
insert into public.arena_rooms
  (id, code, name, host_id, question_count, seconds_per_question,
   status, expires_at, created_at, finished_at)
values
  ('e1000000-0000-0000-0000-000000000001', 'UPDEFH', 'Old finished',
   'e0000000-0000-0000-0000-0000000000a1', 1, 30, 'finished',
   now() - interval '30 hours', now() - interval '31 hours', now() - interval '30 hours');
set role service_role;
select public.arena_cleanup() as cleaned \gset
select pg_temp.expect(
  exists (select 1 from public.arena_rooms
          where id = 'e1000000-0000-0000-0000-000000000001'),
  'a 48-hour window keeps rooms finished 30 hours ago');
reset role;
update public.app_config set value = '2' where key = 'arena_finished_room_hours';
set role service_role;
select public.arena_cleanup() as cleaned2 \gset
select pg_temp.expect(
  (:'cleaned2'::jsonb->>'rooms_deleted')::int >= 1
  and not exists (select 1 from public.arena_rooms
                  where id = 'e1000000-0000-0000-0000-000000000001'),
  'shortening the window lets cleanup remove rooms past it');

-- ----------------------------------------------------------- permissions
reset role;
select set_config('request.jwt.claim.sub',
  'e0000000-0000-0000-0000-0000000000a2', false);
set role authenticated;
select pg_temp.refused($$select * from public.squad_messages limit 1$$,
  'permission denied', 'signed-in app users cannot read the chat table directly');
select pg_temp.refused(
  $$insert into public.squad_messages (squad_id, user_id, body)
    values ('00000000-0000-0000-0000-000000000000',
            'e0000000-0000-0000-0000-0000000000a2', 'hi')$$,
  'permission denied', 'signed-in app users cannot insert into the chat table');
select pg_temp.refused(
  $$select public.arena_list_squad_messages(
      'e0000000-0000-0000-0000-0000000000a2'::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid, null, 50)$$,
  'permission denied', 'signed-in app users cannot call squad chat RPCs directly');
reset role;
rollback;
select 'PASSED: arena upgrade' as result;
