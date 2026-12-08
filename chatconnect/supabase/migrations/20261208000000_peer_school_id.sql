-- ChatConnect: second sign-in step for Peer Facilitators (school ID).
-- Run after 20261130000000_counselor_office.sql.
--
-- Like counselors and their staff ID: after email + password in the
-- Guidance Office portal, a Peer Facilitator must enter their own WVSU
-- school ID (the one on their profile). verify_peer_school_id() checks it.
-- A peer's access to the students who wrote to them (and peer_escalate)
-- also requires that the *current login session* passed this check, so
-- skipping the screen gets a peer nothing.
--
-- IDs are compared ignoring case, spaces and dashes. 5 wrong tries in a row
-- lock verification for 15 minutes.
--
-- A peer's own student side (Kai, their own chats with peers or the
-- Guidance Office) is unchanged and needs no school ID.

-- ------------------------------------------------------------------ tables
create table if not exists public.peer_id_checks (
  user_id          uuid primary key references public.profiles (id) on delete cascade,
  failed_attempts  int not null default 0,
  locked_until     timestamptz
);

-- One row per login session that passed the school ID check.
create table if not exists public.peer_id_sessions (
  session_id   uuid primary key,
  user_id      uuid not null references public.profiles (id) on delete cascade,
  verified_at  timestamptz not null default now()
);

-- RLS on with no policies: the app can't read or write these directly.
alter table public.peer_id_checks enable row level security;
alter table public.peer_id_sessions enable row level security;

create or replace function public.normalize_school_id(raw text)
returns text
language sql immutable
as $$
  select regexp_replace(upper(coalesce(raw, '')), '[^A-Z0-9]', '', 'g');
$$;

-- ------------------------------------------------ portal peer access check
-- An approved, active peer whose current login passed the school ID check.
create or replace function public.is_portal_peer()
returns boolean
language sql stable security definer set search_path = public
as $$
  select public.is_active_peer(auth.uid())
     and exists (
       select 1 from public.peer_id_sessions
        where session_id = public.current_session_id()
          and user_id = auth.uid());
$$;
revoke all on function public.is_portal_peer() from public, anon;
grant execute on function public.is_portal_peer() to authenticated;

-- ------------------------------------------------------- school ID check
-- Returns one of: 'ok', 'wrong', 'locked', 'no_id', 'not_peer'.
create or replace function public.verify_peer_school_id(p_school_id text)
returns text
language plpgsql security definer set search_path = public
as $$
declare
  rec public.peer_id_checks%rowtype;
  sid uuid := public.current_session_id();
  expected text;
begin
  if auth.uid() is null or sid is null
     or not public.is_active_peer(auth.uid()) then
    return 'not_peer';
  end if;

  select public.normalize_school_id(student_id) into expected
    from public.profiles where id = auth.uid();
  if coalesce(expected, '') = '' then
    return 'no_id';
  end if;

  insert into public.peer_id_checks (user_id) values (auth.uid())
  on conflict (user_id) do nothing;
  select * into rec from public.peer_id_checks
   where user_id = auth.uid() for update;

  if rec.locked_until is not null and rec.locked_until > now() then
    return 'locked';
  end if;

  if public.normalize_school_id(p_school_id) = expected then
    update public.peer_id_checks
       set failed_attempts = 0, locked_until = null
     where user_id = auth.uid();
    insert into public.peer_id_sessions (session_id, user_id)
    values (sid, auth.uid())
    on conflict (session_id) do update set verified_at = now();
    return 'ok';
  end if;

  update public.peer_id_checks
     set failed_attempts = failed_attempts + 1,
         locked_until = case when failed_attempts + 1 >= 5
                             then now() + interval '15 minutes' end
   where user_id = auth.uid();
  return case when rec.failed_attempts + 1 >= 5 then 'locked' else 'wrong' end;
end;
$$;
revoke all on function public.verify_peer_school_id(text) from public, anon;
grant execute on function public.verify_peer_school_id(text) to authenticated;

-- Has this login session already passed the check? (So a page reload
-- doesn't ask again.)
create or replace function public.peer_school_id_verified()
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.peer_id_sessions
     where session_id = public.current_session_id() and user_id = auth.uid()
  );
$$;
revoke all on function public.peer_school_id_verified() from public, anon;
grant execute on function public.peer_school_id_verified() to authenticated;

-- --------------------------------------- peer side now needs the check
-- Students keep seeing their own threads. The peer side needs a verified
-- portal session. peer_messages read/send go through this policy too.
drop policy if exists "peer threads: members" on public.peer_threads;
create policy "peer threads: members" on public.peer_threads
  for select using (
    student_id = auth.uid()
    or (peer_id = auth.uid() and public.is_portal_peer())
  );

create or replace function public.peer_escalate(p_thread uuid, p_note text)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  sid uuid;
begin
  select student_id into sid from public.peer_threads
   where id = p_thread and peer_id = auth.uid()
     and public.is_portal_peer();
  if sid is null then
    raise exception 'Not your conversation';
  end if;
  insert into public.crisis_alerts (student_id, source, excerpt)
  values (sid, 'peer', nullif(left(btrim(coalesce(p_note, '')), 500), ''));
end;
$$;
revoke all on function public.peer_escalate(uuid, text) from public, anon;
grant execute on function public.peer_escalate(uuid, text) to authenticated;
