-- BrainWake database, part 33: Arena room history, reveal hold, get-ready
-- countdown and lobby edits.
--
-- * Every finished attempt is archived before a rematch reuses the room.
--   History lists each attempt separately and every attempt can still be
--   reviewed, including after one or more rematches in the same room.
-- * A revealed answer stays visible for at least five seconds. After the
--   last active player answers, the next question (or the final board)
--   waits until five seconds after that last answer.
-- * Starting or rematching a room first enters a five-second get-ready
--   countdown. No question is loaded until the countdown ends.
-- * The host can change the name, topics, question count, timing and
--   reveal mode while the room is still in the lobby. The room id, code,
--   link and players stay the same.
--
-- New archive tables keep RLS with no client policies and are granted to
-- service_role only. Answer keys are still withheld until review.

-- ------------------------------------------------------ countdown column
alter table public.arena_rooms
  add column if not exists starts_at timestamptz;
alter table public.arena_rooms
  add column if not exists attempt integer not null default 1;
alter table public.arena_rooms drop constraint if exists arena_rooms_attempt_check;
alter table public.arena_rooms add constraint arena_rooms_attempt_check
  check (attempt >= 1);

-- ---------------------------------------------------- archived attempts
-- Each row is one finished attempt in a room, snapshotted before a
-- rematch resets the live room. Rows follow the live room and are also
-- deleted once they pass the finished-room expiry window.
create table if not exists public.arena_room_attempts (
  id                    uuid primary key default gen_random_uuid(),
  room_id               uuid not null references public.arena_rooms (id) on delete cascade,
  attempt               integer not null check (attempt >= 1),
  code                  text not null,
  name                  text not null,
  host_id               uuid not null references auth.users (id) on delete cascade,
  status                text not null default 'finished'
                        check (status in ('finished', 'cancelled', 'expired')),
  question_count        smallint not null check (question_count between 1 and 50),
  seconds_per_question  smallint not null check (seconds_per_question between 5 and 120),
  reveal_mode           text not null default 'each'
                        check (reveal_mode in ('each', 'end')),
  uses_premium          boolean not null default false,
  current_index         smallint not null default 0 check (current_index >= 0),
  starts_at             timestamptz,
  question_started_at   timestamptz,
  question_deadline     timestamptz,
  expires_at            timestamptz not null,
  started_at            timestamptz,
  finished_at           timestamptz,
  created_at            timestamptz not null,
  archived_at           timestamptz not null default now(),
  unique (room_id, attempt)
);
create index if not exists arena_room_attempts_room_idx
  on public.arena_room_attempts (room_id, attempt desc);
create index if not exists arena_room_attempts_expiry_idx
  on public.arena_room_attempts (coalesce(finished_at, expires_at));

create table if not exists public.arena_room_attempt_topics (
  attempt_id  uuid not null references public.arena_room_attempts (id) on delete cascade,
  topic_id    text not null references public.topics (id),
  primary key (attempt_id, topic_id)
);

create table if not exists public.arena_room_attempt_questions (
  attempt_id   uuid not null references public.arena_room_attempts (id) on delete cascade,
  position     smallint not null check (position >= 1),
  question_id  text not null references public.questions (id),
  primary key (attempt_id, position),
  unique (attempt_id, question_id)
);

create table if not exists public.arena_room_attempt_players (
  attempt_id       uuid not null references public.arena_room_attempts (id) on delete cascade,
  user_id          uuid not null references auth.users (id) on delete cascade,
  joined_at        timestamptz not null default now(),
  last_seen_at     timestamptz not null default now(),
  left_at          timestamptz,
  score            integer not null default 0 check (score >= 0),
  correct_count    integer not null default 0 check (correct_count >= 0),
  answered_count   integer not null default 0 check (answered_count >= 0),
  total_time_ms    bigint not null default 0 check (total_time_ms >= 0),
  primary key (attempt_id, user_id)
);
create index if not exists arena_room_attempt_players_user_idx
  on public.arena_room_attempt_players (user_id, attempt_id);

create table if not exists public.arena_room_attempt_answers (
  attempt_id        uuid not null,
  user_id           uuid not null,
  position          smallint not null check (position >= 1),
  question_id       text not null references public.questions (id),
  client_answer_id  uuid not null,
  answer            text not null default '' check (length(answer) <= 1000),
  correct           boolean not null,
  elapsed_ms        integer not null default 0 check (elapsed_ms >= 0),
  points            integer not null default 0 check (points >= 0),
  answered_at       timestamptz not null default now(),
  primary key (attempt_id, user_id, position),
  unique (attempt_id, user_id, client_answer_id),
  foreign key (attempt_id, user_id)
    references public.arena_room_attempt_players (attempt_id, user_id) on delete cascade,
  foreign key (attempt_id, position)
    references public.arena_room_attempt_questions (attempt_id, position) on delete cascade
);

alter table public.arena_room_attempts enable row level security;
alter table public.arena_room_attempt_topics enable row level security;
alter table public.arena_room_attempt_questions enable row level security;
alter table public.arena_room_attempt_players enable row level security;
alter table public.arena_room_attempt_answers enable row level security;

revoke all on
  public.arena_room_attempts,
  public.arena_room_attempt_topics,
  public.arena_room_attempt_questions,
  public.arena_room_attempt_players,
  public.arena_room_attempt_answers
  from public, anon, authenticated;
grant select, insert, update, delete on
  public.arena_room_attempts,
  public.arena_room_attempt_topics,
  public.arena_room_attempt_questions,
  public.arena_room_attempt_players,
  public.arena_room_attempt_answers
  to service_role;

-- SERVER ONLY. Snapshot the live room's current attempt. Called by
-- arena_rematch_room while the room row is locked and before it resets.
create or replace function public.arena_archive_room_attempt(room_id uuid) returns uuid
language plpgsql volatile security definer set search_path = public as $$
declare
  r public.arena_rooms%rowtype;
  new_id uuid;
begin
  select * into r from public.arena_rooms where id = room_id;
  if not found then
    raise exception 'No such room.' using errcode = 'P0002';
  end if;
  insert into public.arena_room_attempts
    (room_id, attempt, code, name, host_id, status, question_count,
     seconds_per_question, reveal_mode, uses_premium, current_index,
     starts_at, question_started_at, question_deadline, expires_at,
     started_at, finished_at, created_at)
  values
    (r.id, r.attempt, r.code, r.name, r.host_id, r.status, r.question_count,
     r.seconds_per_question, r.reveal_mode, r.uses_premium, r.current_index,
     r.starts_at, r.question_started_at, r.question_deadline, r.expires_at,
     r.started_at, r.finished_at, r.created_at)
  returning id into new_id;

  insert into public.arena_room_attempt_topics (attempt_id, topic_id)
  select new_id, rt.topic_id
    from public.arena_room_topics rt
    where rt.room_id = r.id;

  insert into public.arena_room_attempt_questions (attempt_id, position, question_id)
  select new_id, rq.position, rq.question_id
    from public.arena_room_questions rq
    where rq.room_id = r.id;

  insert into public.arena_room_attempt_players
    (attempt_id, user_id, joined_at, last_seen_at, left_at, score,
     correct_count, answered_count, total_time_ms)
  select new_id, p.user_id, p.joined_at, p.last_seen_at, p.left_at, p.score,
         p.correct_count, p.answered_count, p.total_time_ms
    from public.arena_room_players p
    where p.room_id = r.id;

  insert into public.arena_room_attempt_answers
    (attempt_id, user_id, position, question_id, client_answer_id, answer,
     correct, elapsed_ms, points, answered_at)
  select new_id, a.user_id, a.position, a.question_id, a.client_answer_id,
         a.answer, a.correct, a.elapsed_ms, a.points, a.answered_at
    from public.arena_room_answers a
    where a.room_id = r.id;

  return new_id;
end $$;
revoke all on function public.arena_archive_room_attempt(uuid) from public, anon, authenticated;
grant execute on function public.arena_archive_room_attempt(uuid) to service_role;

-- ------------------------------------------------------------- room state
-- Room state with the get-ready start time, selected topics for lobby
-- edits, and current attempt number. Never includes answer keys for an
-- unanswered or not-yet-revealed question. While the get-ready countdown
-- runs current_index is 0, so no question is returned.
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
  if mine.user_id is not null and r.status = 'playing' and r.current_index >= 1 then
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
        'answered_current', case when r.status = 'playing' and r.current_index >= 1 then exists (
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

  if r.status = 'playing' and r.current_index >= 1
     and mine.user_id is not null and mine.left_at is null and not answered_current then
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
  elsif r.status = 'playing' and r.current_index >= 1
        and mine.user_id is not null and answered_current then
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
      'attempt', r.attempt,
      'starts_at', r.starts_at,
      'question_started_at', r.question_started_at,
      'question_deadline', r.question_deadline,
      'expires_at', r.expires_at,
      'started_at', r.started_at,
      'finished_at', r.finished_at,
      'created_at', r.created_at,
      'topics', coalesce((
        select jsonb_agg(rt.topic_id order by rt.topic_id)
        from public.arena_room_topics rt
        where rt.room_id = r.id
      ), '[]'::jsonb),
      'units', '[]'::jsonb,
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

-- Per-question timeline. A live question accepts answers until its
-- deadline plus one second of network grace. A question (or the final
-- board) only advances once every active player has answered and five
-- seconds have passed since the latest active answer. If the timer runs
-- out first, any late submitted answer still keeps its reveal for five
-- seconds. Starting a room first holds current_index at 0 until starts_at.
create or replace function public.arena_sync_room(room_id uuid) returns void
language plpgsql volatile security definer set search_path = public as $$
declare
  r public.arena_rooms%rowtype;
  active_count integer;
  all_answered boolean;
  next_start timestamptz;
  next_deadline timestamptz;
  remaining integer;
  latest_answer timestamptz;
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

  -- Get-ready countdown: no question exists yet. Once starts_at passes,
  -- the first question begins with its full answer window.
  if r.current_index < 1 then
    if r.starts_at is null then
      update public.arena_rooms set starts_at = now() where id = r.id;
      r.starts_at := now();
    end if;
    if now() < r.starts_at then
      return;
    end if;
    next_start := now();
    next_deadline := next_start + make_interval(secs => r.seconds_per_question);
    remaining := greatest(r.question_count, 1);
    update public.arena_rooms
      set current_index = 1,
          question_started_at = next_start,
          question_deadline = next_deadline,
          expires_at = next_start
            + make_interval(secs => remaining * (r.seconds_per_question + 6))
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
            expires_at = next_start
              + make_interval(secs => remaining * (r.seconds_per_question + 6))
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
    select max(a.answered_at) into latest_answer
      from public.arena_room_answers a
      join public.arena_room_players p
        on p.room_id = a.room_id and p.user_id = a.user_id
      where a.room_id = r.id
        and a.position = r.current_index
        and p.left_at is null;

    if all_answered then
      -- Everyone answered: hold the reveal for five seconds after the
      -- last active submission, then move on.
      if latest_answer is null
         or now() < latest_answer + interval '5 seconds' then
        return;
      end if;
    else
      -- Timer expiry still allows one second of network grace, plus the
      -- five-second reveal hold for any answer that arrived late.
      if now() <= r.question_deadline + interval '1 second' then
        return;
      end if;
      if latest_answer is not null
         and now() < latest_answer + interval '5 seconds' then
        return;
      end if;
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
          expires_at = next_start
            + make_interval(secs => remaining * (r.seconds_per_question + 6))
      where id = r.id;
    r.current_index := r.current_index + 1;
    r.question_started_at := next_start;
    r.question_deadline := next_deadline;
  end loop;
end $$;
revoke all on function public.arena_sync_room(uuid) from public, anon, authenticated;
grant execute on function public.arena_sync_room(uuid) to service_role;

-- --------------------------------------------------------------- room RPCs

-- Host starts the game. At least two active players are required. The
-- room first shows a five-second get-ready countdown with no question.
create or replace function public.arena_start_room(actor uuid, room uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  r public.arena_rooms%rowtype;
  started timestamptz := now();
  ready_at timestamptz := started + interval '5 seconds';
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

  total_window := r.question_count * (r.seconds_per_question + 6);
  update public.arena_rooms
    set status = 'playing',
        current_index = 0,
        started_at = started,
        starts_at = ready_at,
        question_started_at = null,
        question_deadline = null,
        finished_at = null,
        expires_at = ready_at + make_interval(secs => total_window)
    where id = r.id;
  return public.arena_room_state(actor, r.id);
end $$;

-- Host edits a lobby room's setup. The room id, code, link and players do
-- not change; only the name (when given) and fresh question selection are
-- replaced.
create function public.arena_update_room(
  actor uuid,
  room uuid,
  topics text[] default null,
  units text[] default null,
  question_count integer default null,
  seconds_per_question integer default null,
  reveal_mode text default 'each',
  new_name text default null
) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
#variable_conflict use_column
declare
  r public.arena_rooms%rowtype;
  clean_name text := nullif(trim(coalesce(new_name, '')), '');
  given_topics text[];
  given_units text[];
  clean_topics text[];
  max_q integer := least(greatest(public.arena_config_int('arena_max_questions', 20), 1), 50);
  min_sec integer := least(greatest(public.arena_config_int('arena_min_seconds', 5), 1), 120);
  max_sec integer := least(greatest(public.arena_config_int('arena_max_seconds', 120), 1), 300);
  available integer;
begin
  select * into r from public.arena_rooms where id = room for update;
  if not found then
    raise exception 'No such room.' using errcode = 'P0002';
  end if;
  if not exists (select 1 from public.profiles where id = actor) then
    raise exception 'No such account.' using errcode = 'P0002';
  end if;
  if r.host_id <> actor then
    raise exception 'Only the host can edit this room.' using errcode = '42501';
  end if;
  if r.status = 'lobby' and r.expires_at <= now() then
    update public.arena_rooms
      set status = 'expired', finished_at = coalesce(finished_at, expires_at)
      where id = r.id;
    raise exception 'This room has expired.' using errcode = '23514';
  end if;
  if r.status <> 'lobby' then
    raise exception 'Room settings can only be changed in the lobby.' using errcode = '23514';
  end if;
  if not public.account_is_paid(actor) then
    raise exception 'Live rooms need a paid plan.' using errcode = '42501';
  end if;
  if new_name is not null then
    if clean_name is null or char_length(clean_name) < 1 or char_length(clean_name) > 60 then
      raise exception 'Give your room a name of 1 to 60 characters.' using errcode = '23514';
    end if;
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
          from unnest(coalesce(arena_update_room.topics, '{}'::text[])) t
          where trim(coalesce(t, '')) <> '') s;
  select coalesce(array_agg(distinct x order by x), '{}'::text[]) into given_units
    from (select trim(coalesce(u, '')) as x
          from unnest(coalesce(arena_update_room.units, '{}'::text[])) u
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

  -- Set the new count first: the question guard checks it while the fresh
  -- question list is inserted.
  update public.arena_rooms
    set name = coalesce(clean_name, name),
        question_count = arena_update_room.question_count,
        seconds_per_question = arena_update_room.seconds_per_question,
        reveal_mode = arena_update_room.reveal_mode
    where id = r.id;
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
      limit arena_update_room.question_count
    ) picked;
  update public.arena_rooms r
    set uses_premium = exists (
      select 1
      from public.arena_room_questions rq
      join public.questions q on q.id = rq.question_id
      join public.topics t on t.id = q.topic_id
      where rq.room_id = r.id and t.access = 'paid')
    where r.id = arena_update_room.room;
  return public.arena_room_state(actor, arena_update_room.room);
end $$;
revoke all on function public.arena_update_room(uuid, uuid, text[], text[], integer, integer, text, text)
  from public, anon, authenticated;
grant execute on function public.arena_update_room(uuid, uuid, text[], text[], integer, integer, text, text)
  to service_role;

-- Host sets up a fresh game in the same finished room/code. The finished
-- attempt is archived first so history keeps it reviewable. Players stay;
-- scores and answers reset; new topics/questions/count/timing are used;
-- the room then enters the same five-second get-ready countdown.
create or replace function public.arena_rematch_room(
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
  ready_at timestamptz := started + interval '5 seconds';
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

  -- Keep the finished attempt before wiping the live room's data.
  perform public.arena_archive_room_attempt(r.id);

  delete from public.arena_room_answers where room_id = r.id;
  delete from public.arena_room_questions where room_id = r.id;
  delete from public.arena_room_topics where room_id = r.id;

  total_window := question_count * (seconds_per_question + 6);
  update public.arena_rooms
    set question_count = arena_rematch_room.question_count,
        seconds_per_question = arena_rematch_room.seconds_per_question,
        reveal_mode = arena_rematch_room.reveal_mode,
        attempt = r.attempt + 1,
        status = 'playing',
        current_index = 0,
        started_at = started,
        starts_at = ready_at,
        question_started_at = null,
        question_deadline = null,
        finished_at = null,
        expires_at = ready_at + make_interval(secs => total_window)
    where id = r.id;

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
      limit arena_rematch_room.question_count
    ) picked;
  update public.arena_room_players
    set score = 0, correct_count = 0, answered_count = 0, total_time_ms = 0
    where room_id = r.id;
  update public.arena_rooms r
    set uses_premium = exists (
      select 1
      from public.arena_room_questions rq
      join public.questions q on q.id = rq.question_id
      join public.topics t on t.id = q.topic_id
      where rq.room_id = r.id and t.access = 'paid')
    where r.id = arena_rematch_room.room;
  return public.arena_room_state(actor, arena_rematch_room.room);
end $$;
revoke all on function public.arena_rematch_room(uuid, uuid, text[], text[], integer, integer, text)
  from public, anon, authenticated;
grant execute on function public.arena_rematch_room(uuid, uuid, text[], text[], integer, integer, text)
  to service_role;

-- ------------------------------------------------------------- reviews/history

-- Review either the room's current (finished) attempt or an archived one.
-- Passing an archived attempt id as the room also works, so a history row's
-- id can be opened directly. Non-members and expired attempts are refused.
drop function if exists public.arena_room_review(uuid, uuid);
create function public.arena_room_review(
  actor uuid,
  room uuid,
  attempt uuid default null
) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  r public.arena_rooms%rowtype;
  a public.arena_room_attempts%rowtype;
  live_id uuid := room;
  archive_id uuid := attempt;
  resolved_archive uuid;
  state jsonb;
  questions_json jsonb;
  players_json jsonb;
  results_json jsonb;
  mine public.arena_room_attempt_players%rowtype;
  hours integer := public.arena_finished_room_hours();
begin
  -- A non-live id can only be an archived attempt id.
  if not exists (select 1 from public.arena_rooms where id = room) then
    select x.room_id, x.id into live_id, resolved_archive
      from public.arena_room_attempts x
      where x.id = room;
    if not found then
      raise exception 'No such room.' using errcode = 'P0002';
    end if;
    if archive_id is null then
      archive_id := resolved_archive;
    elsif archive_id <> resolved_archive then
      raise exception 'That room attempt is not available.' using errcode = 'P0002';
    end if;
  end if;

  if archive_id is not null then
    select * into a from public.arena_room_attempts x
      where x.id = archive_id and x.room_id = live_id;
    if not found then
      raise exception 'That room attempt is not available.' using errcode = 'P0002';
    end if;
    if not exists (
      select 1 from public.arena_room_attempt_players p
      where p.attempt_id = a.id and p.user_id = actor
    ) then
      raise exception 'You are not in this room.' using errcode = '42501';
    end if;
    if coalesce(a.finished_at, a.expires_at)
       <= now() - make_interval(hours => hours) then
      raise exception 'This room is no longer available.' using errcode = 'P0002';
    end if;

    select * into mine from public.arena_room_attempt_players p
      where p.attempt_id = a.id and p.user_id = actor;

    select coalesce(jsonb_agg(
        jsonb_build_object(
          'user_id', p.user_id,
          'display_name', coalesce(public.arena_display_name(p.user_id), 'Learner'),
          'is_host', p.user_id = a.host_id,
          'is_you', p.user_id = actor,
          'joined_at', p.joined_at,
          'left', p.left_at is not null,
          'answered_current', false,
          'score', p.score,
          'correct_count', p.correct_count,
          'answered_count', p.answered_count,
          'total_time_ms', p.total_time_ms
        )
        order by (p.user_id = a.host_id) desc, p.joined_at, p.user_id
      ), '[]'::jsonb)
      into players_json
    from public.arena_room_attempt_players p
    where p.attempt_id = a.id;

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
               'is_you', p.user_id = actor,
               'score', p.score,
               'correct_count', p.correct_count,
               'answered_count', p.answered_count,
               'total_time_ms', p.total_time_ms,
               'left', p.left_at is not null
             ) as row_json
      from public.arena_room_attempt_players p
      where p.attempt_id = a.id
    ) ranked;

    state := jsonb_build_object(
      'room', jsonb_build_object(
        'id', a.room_id,
        'attempt_id', a.id,
        'attempt', a.attempt,
        'code', a.code,
        'name', a.name,
        'share_url', 'https://brainoclock.onrender.com/join.html?room=' || a.code,
        'host_id', a.host_id,
        'host_name', coalesce(public.arena_display_name(a.host_id), 'Learner'),
        'status', a.status,
        'question_count', a.question_count,
        'seconds_per_question', a.seconds_per_question,
        'reveal_mode', a.reveal_mode,
        'uses_premium', a.uses_premium,
        'current_index', a.current_index,
        'starts_at', a.starts_at,
        'question_started_at', a.question_started_at,
        'question_deadline', a.question_deadline,
        'expires_at', a.expires_at,
        'started_at', a.started_at,
        'finished_at', a.finished_at,
        'created_at', a.created_at,
        'topics', coalesce((
          select jsonb_agg(at.topic_id order by at.topic_id)
          from public.arena_room_attempt_topics at
          where at.attempt_id = a.id
        ), '[]'::jsonb),
        'units', '[]'::jsonb,
        'is_host', a.host_id = actor,
        'server_time', now()
      ),
      'players', players_json,
      'you', jsonb_build_object(
        'user_id', mine.user_id,
        'left', mine.left_at is not null,
        'answered_current', false,
        'score', mine.score,
        'correct_count', mine.correct_count,
        'answered_count', mine.answered_count,
        'total_time_ms', mine.total_time_ms
      ),
      'question', null,
      'your_answer', null,
      'results', results_json
    );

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
        'your_answer', case when aa.attempt_id is null then null else jsonb_build_object(
          'answer', aa.answer,
          'correct', aa.correct,
          'elapsed_ms', aa.elapsed_ms,
          'points', aa.points,
          'answered_at', aa.answered_at
        ) end
      ) order by rq.position), '[]'::jsonb)
      into questions_json
    from public.arena_room_attempt_questions rq
    join public.questions q on q.id = rq.question_id
    left join public.arena_room_attempt_answers aa
      on aa.attempt_id = rq.attempt_id and aa.position = rq.position
      and aa.user_id = actor
    where rq.attempt_id = a.id;
    return state || jsonb_build_object('questions', questions_json);
  end if;

  -- Live (latest) attempt.
  select * into r from public.arena_rooms where id = live_id;
  if not found then
    raise exception 'No such room.' using errcode = 'P0002';
  end if;
  perform public.arena_sync_room(live_id);
  select * into r from public.arena_rooms where id = live_id;
  if not exists (
    select 1 from public.arena_room_players p
    where p.room_id = live_id and p.user_id = actor
  ) then
    raise exception 'You are not in this room.' using errcode = '42501';
  end if;
  if r.status not in ('finished', 'cancelled', 'expired') then
    raise exception 'Finish the game before reviewing it.' using errcode = '23514';
  end if;
  if coalesce(r.finished_at, r.expires_at)
     <= now() - make_interval(hours => hours) then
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
      'your_answer', case when ans.room_id is null then null else jsonb_build_object(
        'answer', ans.answer,
        'correct', ans.correct,
        'elapsed_ms', ans.elapsed_ms,
        'points', ans.points,
        'answered_at', ans.answered_at
      ) end
    ) order by rq.position), '[]'::jsonb)
    into questions_json
  from public.arena_room_questions rq
  join public.questions q on q.id = rq.question_id
  left join public.arena_room_answers ans
    on ans.room_id = rq.room_id and ans.position = rq.position and ans.user_id = actor
  where rq.room_id = live_id;
  state := public.arena_room_state(actor, live_id);
  return state || jsonb_build_object('questions', questions_json);
end $$;
revoke all on function public.arena_room_review(uuid, uuid, uuid) from public, anon, authenticated;
grant execute on function public.arena_room_review(uuid, uuid, uuid) to service_role;

-- Attempts for the Reports > Arena tab: every archived live-room attempt
-- plus the live room's current attempt, and squad challenges. Archived
-- rows use their own archive id as 'id' and keep room_id for reference.
create or replace function public.arena_history(actor uuid) returns jsonb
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
      order by sort_at desc nulls last, room_id, attempt desc, row_id), '[]'::jsonb)
    into rooms_json
  from (
    select sort_at, room_id, attempt, row_id, row_json
    from (
      select coalesce(a.finished_at, a.started_at, a.created_at, a.archived_at) as sort_at,
             a.room_id as room_id,
             a.attempt as attempt,
             a.id as row_id,
             jsonb_build_object(
               'kind', 'room',
               'id', a.id,
               'room_id', a.room_id,
               'attempt_id', a.id,
               'attempt', a.attempt,
               'code', a.code,
               'name', a.name,
               'status', a.status,
               'host_id', a.host_id,
               'host_name', coalesce(public.arena_display_name(a.host_id), 'Learner'),
               'question_count', a.question_count,
               'seconds_per_question', a.seconds_per_question,
               'reveal_mode', a.reveal_mode,
               'player_count', (
                 select count(*) from public.arena_room_attempt_players x
                 where x.attempt_id = a.id and x.left_at is null),
               'your_score', p.score,
               'your_correct', p.correct_count,
               'your_answered', p.answered_count,
               'your_time_ms', p.total_time_ms,
               'joined_at', p.joined_at,
               'left', p.left_at is not null,
               'created_at', a.created_at,
               'started_at', a.started_at,
               'finished_at', a.finished_at,
               'can_review', a.status in ('finished', 'cancelled', 'expired')
                 and coalesce(a.finished_at, a.expires_at)
                     > now() - make_interval(hours => hours)
             ) as row_json
      from public.arena_room_attempts a
      join public.arena_room_attempt_players p
        on p.attempt_id = a.id and p.user_id = actor

      union all

      select coalesce(r.finished_at, r.started_at, r.created_at) as sort_at,
             r.id as room_id,
             r.attempt as attempt,
             r.id as row_id,
             jsonb_build_object(
               'kind', 'room',
               'id', r.id,
               'room_id', r.id,
               'attempt_id', null::uuid,
               'attempt', r.attempt,
               'code', r.code,
               'name', r.name,
               'status', r.status,
               'host_id', r.host_id,
               'host_name', coalesce(public.arena_display_name(r.host_id), 'Learner'),
               'question_count', r.question_count,
               'seconds_per_question', r.seconds_per_question,
               'reveal_mode', r.reveal_mode,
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
    ) combined
    order by sort_at desc nulls last, room_id, attempt desc, row_id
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
-- Archived attempts also expire on their own finished-room window, even
-- while the live room is on a newer attempt.
create or replace function public.arena_cleanup() returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  lobby_expired integer;
  live_expired integer;
  challenges_expired integer;
  attempts_deleted integer;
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

  delete from public.arena_room_attempts
    where coalesce(finished_at, expires_at) <= now() - retention;
  get diagnostics attempts_deleted = row_count;

  delete from public.arena_rooms
    where status in ('finished', 'cancelled', 'expired')
      and coalesce(finished_at, expires_at) <= now() - retention;
  get diagnostics rooms_deleted = row_count;

  return jsonb_build_object(
    'lobby_expired', lobby_expired,
    'live_expired', live_expired,
    'challenges_expired', challenges_expired,
    'attempts_deleted', attempts_deleted,
    'rooms_deleted', rooms_deleted
  );
end $$;
revoke all on function public.arena_cleanup() from public, anon, authenticated;
grant execute on function public.arena_cleanup() to service_role;
