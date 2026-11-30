-- ChatConnect: Guidance Office tools, part 2.
-- Run after 20261128000000_counselor_tools.sql. Safe to run again.
--
--   appointments        + outcome, no double-booking of a counselor
--   crisis_alerts       + alert_ref (no duplicates when the app and the Kai
--                         backend both report), 'peer' source
--   crisis_alert_events   who did what on an alert, and when
--   counselor_hours / counselor_blocks   availability; available_slots()
--   office_settings       out-of-office reply (SRS FR-02-03)
--   counselor_threads   + read receipts
--   student_assignments / referrals / record_access_log
--   handoff_requests      "Talk to a human" from Kai chat
--   peer_*                Peer Facilitators

-- ============================================================ appointments
alter table public.appointments add column if not exists outcome text;
alter table public.appointments drop constraint if exists appointments_outcome_check;
alter table public.appointments add constraint appointments_outcome_check
  check (outcome in ('completed', 'no_show', 'follow_up'));

drop policy if exists "appointments: students request" on public.appointments;
create policy "appointments: students request" on public.appointments
  for insert with check (
    student_id = auth.uid()
    and status = 'pending'
    and handled_by is null
    and counselor_note is null
    and meet_link is null
    and calendar_event_link is null
    and calendar_event_id is null
    and outcome is null
  );

-- A counselor can't have two confirmed sessions (45 min) that overlap.
create or replace function public.check_session_overlap()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if new.status <> 'confirmed' or new.handled_by is null then
    return new;
  end if;
  if tg_op = 'UPDATE'
     and old.status = new.status
     and old.preferred_at = new.preferred_at
     and old.handled_by is not distinct from new.handled_by then
    return new;
  end if;
  -- One booking at a time per counselor, so two can't slip past the check.
  perform pg_advisory_xact_lock(hashtextextended(new.handled_by::text, 0));
  if exists (
    select 1 from public.appointments a
     where a.id <> new.id
       and a.status = 'confirmed'
       and a.handled_by = new.handled_by
       and a.preferred_at < new.preferred_at + interval '45 minutes'
       and a.preferred_at + interval '45 minutes' > new.preferred_at
  ) then
    raise exception 'SESSION_OVERLAP' using errcode = '23P01';
  end if;
  return new;
end;
$$;

drop trigger if exists appointments_overlap on public.appointments;
create trigger appointments_overlap before insert or update on public.appointments
  for each row execute function public.check_session_overlap();

-- =========================================================== crisis alerts
-- Lets the Kai backend insert with the student's own token; RLS still
-- requires student_id = auth.uid().
alter table public.crisis_alerts alter column student_id set default auth.uid();
alter table public.crisis_alerts add column if not exists alert_ref uuid;
create unique index if not exists crisis_alerts_ref_idx
  on public.crisis_alerts (alert_ref);

alter table public.crisis_alerts drop constraint if exists crisis_alerts_source_check;
alter table public.crisis_alerts add constraint crisis_alerts_source_check
  check (source in ('keyword', 'ai', 'peer'));

drop policy if exists "alerts: students raise own" on public.crisis_alerts;
create policy "alerts: students raise own" on public.crisis_alerts
  for insert with check (
    student_id = auth.uid() and status = 'new' and handled_by is null
    and counselor_note is null and source in ('keyword', 'ai')
  );

create table if not exists public.crisis_alert_events (
  id          uuid primary key default gen_random_uuid(),
  alert_id    uuid not null references public.crisis_alerts (id) on delete cascade,
  actor_id    uuid references public.profiles (id),
  status      text not null,
  note        text,
  created_at  timestamptz not null default now()
);
create index if not exists crisis_alert_events_alert_idx
  on public.crisis_alert_events (alert_id, created_at);
alter table public.crisis_alert_events enable row level security;
drop policy if exists "alert events: counselors read" on public.crisis_alert_events;
create policy "alert events: counselors read" on public.crisis_alert_events
  for select using (public.is_counselor());
-- No insert/update/delete policies: only the trigger writes history.

create or replace function public.log_alert_event()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if new.status is distinct from old.status
     or new.handled_by is distinct from old.handled_by
     or new.counselor_note is distinct from old.counselor_note then
    insert into public.crisis_alert_events (alert_id, actor_id, status, note)
    values (
      new.id, auth.uid(), new.status,
      case when new.counselor_note is distinct from old.counselor_note
           then new.counselor_note end
    );
  end if;
  return new;
end;
$$;

drop trigger if exists crisis_alerts_log on public.crisis_alerts;
create trigger crisis_alerts_log after update on public.crisis_alerts
  for each row execute function public.log_alert_event();

-- ============================================================ availability
-- Minutes are from midnight, Asia/Manila. weekday: 1 = Monday … 7 = Sunday.
create table if not exists public.counselor_hours (
  id            uuid primary key default gen_random_uuid(),
  counselor_id  uuid not null references public.profiles (id) on delete cascade,
  weekday       int not null check (weekday between 1 and 7),
  start_min     int not null check (start_min between 0 and 1439),
  end_min       int not null check (end_min between 1 and 1440),
  check (end_min > start_min)
);

create table if not exists public.counselor_blocks (
  id            uuid primary key default gen_random_uuid(),
  counselor_id  uuid not null references public.profiles (id) on delete cascade,
  starts_at     timestamptz not null,
  ends_at       timestamptz not null,
  reason        text check (char_length(reason) <= 200),
  check (ends_at > starts_at)
);

alter table public.counselor_hours enable row level security;
alter table public.counselor_blocks enable row level security;

drop policy if exists "hours: counselors read" on public.counselor_hours;
create policy "hours: counselors read" on public.counselor_hours
  for select using (public.is_counselor());
drop policy if exists "hours: own" on public.counselor_hours;
create policy "hours: own" on public.counselor_hours
  for all using (public.is_counselor() and counselor_id = auth.uid())
  with check (public.is_counselor() and counselor_id = auth.uid());

drop policy if exists "blocks: counselors read" on public.counselor_blocks;
create policy "blocks: counselors read" on public.counselor_blocks
  for select using (public.is_counselor());
drop policy if exists "blocks: own" on public.counselor_blocks;
create policy "blocks: own" on public.counselor_blocks
  for all using (public.is_counselor() and counselor_id = auth.uid())
  with check (public.is_counselor() and counselor_id = auth.uid());

-- Free session times on a day, across all counselors. Students only learn
-- which times are free, never whose, or why one is taken.
-- {"configured": false} = no counselor has set hours; the app then lets
-- the student pick any time, as before.
create or replace function public.available_slots(p_day date)
returns jsonb
language sql stable security definer set search_path = public
as $$
  with hours as (
    select h.* from public.counselor_hours h
      join public.profiles p on p.id = h.counselor_id and p.role = 'counselor'
  ),
  slots as (
    select h.counselor_id,
           g at time zone 'Asia/Manila' as s
      from hours h
      cross join lateral generate_series(
        p_day + make_interval(mins => h.start_min),
        p_day + make_interval(mins => h.end_min - 45),
        interval '45 minutes'
      ) g
     where h.weekday = extract(isodow from p_day)
  ),
  free as (
    select distinct s from slots x
     where s > now()
       and not exists (
         select 1 from public.counselor_blocks b
          where b.counselor_id = x.counselor_id
            and b.starts_at < x.s + interval '45 minutes' and b.ends_at > x.s)
       and not exists (
         select 1 from public.appointments a
          where a.handled_by = x.counselor_id and a.status = 'confirmed'
            and a.preferred_at < x.s + interval '45 minutes'
            and a.preferred_at + interval '45 minutes' > x.s)
  )
  select jsonb_build_object(
    'configured', exists (select 1 from hours),
    'slots', coalesce((select jsonb_agg(s order by s) from free), '[]'::jsonb)
  );
$$;
revoke all on function public.available_slots(date) from public, anon;
grant execute on function public.available_slots(date) to authenticated;

-- =========================================================== out of office
create table if not exists public.office_settings (
  id             int primary key default 1 check (id = 1),
  out_of_office  boolean not null default false,
  ooo_message    text not null default '' check (char_length(ooo_message) <= 1000),
  ooo_until      timestamptz,
  updated_by     uuid references public.profiles (id) on delete set null
);
insert into public.office_settings (id) values (1) on conflict do nothing;
alter table public.office_settings enable row level security;
drop policy if exists "office: everyone reads" on public.office_settings;
create policy "office: everyone reads" on public.office_settings
  for select using (auth.uid() is not null);
drop policy if exists "office: counselors edit" on public.office_settings;
create policy "office: counselors edit" on public.office_settings
  for update using (public.is_counselor())
  with check (public.is_counselor() and updated_by = auth.uid());

alter table public.counselor_messages
  add column if not exists is_auto boolean not null default false;

drop policy if exists "messages: send as self" on public.counselor_messages;
create policy "messages: send as self" on public.counselor_messages
  for insert with check (
    sender_id = auth.uid()
    and not is_auto
    and exists (
      select 1 from public.counselor_threads t
      where t.id = thread_id
        and (t.student_id = auth.uid() or public.is_counselor())
    )
  );

-- An automatic reply must not make a thread look answered.
create or replace function public.bump_thread()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if new.is_auto then return new; end if;
  update public.counselor_threads
     set last_message_at = new.created_at,
         last_message_preview = left(new.body, 140),
         last_sender_id = new.sender_id
   where id = new.thread_id;
  return new;
end;
$$;

-- At most one automatic reply per thread every 4 hours. The app shows the
-- crisis contacts under every automatic reply, so they can't be left out.
create or replace function public.out_of_office_reply()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  o public.office_settings%rowtype;
begin
  if new.is_auto then return new; end if;
  select * into o from public.office_settings where id = 1;
  if not found or not o.out_of_office or o.updated_by is null
     or btrim(o.ooo_message) = ''
     or (o.ooo_until is not null and o.ooo_until <= now()) then
    return new;
  end if;
  if not exists (
    select 1 from public.counselor_threads
     where id = new.thread_id and student_id = new.sender_id
  ) or exists (
    select 1 from public.counselor_messages
     where thread_id = new.thread_id and is_auto
       and created_at > now() - interval '4 hours'
  ) then
    return new;
  end if;
  insert into public.counselor_messages (thread_id, sender_id, body, is_auto, created_at)
  values (new.thread_id, o.updated_by, o.ooo_message, true,
          new.created_at + interval '1 millisecond');
  return new;
end;
$$;

drop trigger if exists counselor_messages_ooo on public.counselor_messages;
create trigger counselor_messages_ooo after insert on public.counselor_messages
  for each row execute function public.out_of_office_reply();

-- =========================================================== read receipts
alter table public.counselor_threads
  add column if not exists student_read_at timestamptz,
  add column if not exists counselor_read_at timestamptz;

create or replace function public.mark_thread_read(p_thread uuid)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if public.is_counselor() then
    update public.counselor_threads set counselor_read_at = now() where id = p_thread;
  else
    update public.counselor_threads set student_read_at = now()
     where id = p_thread and student_id = auth.uid();
  end if;
end;
$$;
revoke all on function public.mark_thread_read(uuid) from public, anon;
grant execute on function public.mark_thread_read(uuid) to authenticated;

-- =============================================== assignments and referrals
create table if not exists public.student_assignments (
  student_id    uuid primary key references public.profiles (id) on delete cascade,
  counselor_id  uuid not null references public.profiles (id) on delete cascade,
  assigned_by   uuid not null references public.profiles (id),
  updated_at    timestamptz not null default now()
);
alter table public.student_assignments enable row level security;
drop policy if exists "assignments: counselors" on public.student_assignments;
create policy "assignments: counselors" on public.student_assignments
  for all using (public.is_counselor())
  with check (public.is_counselor() and assigned_by = auth.uid());

create table if not exists public.referrals (
  id              uuid primary key default gen_random_uuid(),
  student_id      uuid not null references public.profiles (id) on delete cascade,
  from_counselor  uuid not null references public.profiles (id),
  to_counselor    uuid references public.profiles (id),
  to_office       text check (char_length(to_office) <= 200),
  reason          text not null check (char_length(btrim(reason)) between 1 and 2000),
  created_at      timestamptz not null default now(),
  check (num_nonnulls(to_counselor, to_office) = 1)
);
create index if not exists referrals_student_idx on public.referrals (student_id);
alter table public.referrals enable row level security;
drop policy if exists "referrals: counselors read" on public.referrals;
create policy "referrals: counselors read" on public.referrals
  for select using (public.is_counselor());
drop policy if exists "referrals: counselors add" on public.referrals;
create policy "referrals: counselors add" on public.referrals
  for insert with check (public.is_counselor() and from_counselor = auth.uid());

-- =============================================================== audit log
create table if not exists public.record_access_log (
  id          uuid primary key default gen_random_uuid(),
  actor_id    uuid not null references public.profiles (id),
  student_id  uuid not null references public.profiles (id) on delete cascade,
  action      text not null check (char_length(action) <= 80),
  created_at  timestamptz not null default now()
);
create index if not exists record_access_student_idx
  on public.record_access_log (student_id, created_at desc);
alter table public.record_access_log enable row level security;
drop policy if exists "access log: counselors read" on public.record_access_log;
create policy "access log: counselors read" on public.record_access_log
  for select using (public.is_counselor());
drop policy if exists "access log: counselors add own" on public.record_access_log;
create policy "access log: counselors add own" on public.record_access_log
  for insert with check (public.is_counselor() and actor_id = auth.uid());
-- No update/delete policies: entries can't be changed from the app.

-- ========================================================= talk to a human
create table if not exists public.handoff_requests (
  id           uuid primary key default gen_random_uuid(),
  student_id   uuid not null references public.profiles (id) on delete cascade,
  status       text not null default 'open'
               check (status in ('open', 'accepted', 'closed')),
  accepted_by  uuid references public.profiles (id),
  created_at   timestamptz not null default now()
);
create unique index if not exists handoff_one_active
  on public.handoff_requests (student_id) where status in ('open', 'accepted');
alter table public.handoff_requests enable row level security;
drop policy if exists "handoff: read own or counselor" on public.handoff_requests;
create policy "handoff: read own or counselor" on public.handoff_requests
  for select using (student_id = auth.uid() or public.is_counselor());
drop policy if exists "handoff: students ask" on public.handoff_requests;
create policy "handoff: students ask" on public.handoff_requests
  for insert with check (
    student_id = auth.uid() and status = 'open' and accepted_by is null
  );
drop policy if exists "handoff: counselors handle" on public.handoff_requests;
create policy "handoff: counselors handle" on public.handoff_requests
  for update using (public.is_counselor()) with check (public.is_counselor());

-- The student goes back to Kai whenever they want.
create or replace function public.close_my_handoff()
returns void
language sql security definer set search_path = public
as $$
  update public.handoff_requests set status = 'closed'
   where student_id = auth.uid() and status in ('open', 'accepted');
$$;
revoke all on function public.close_my_handoff() from public, anon;
grant execute on function public.close_my_handoff() to authenticated;

-- ======================================================= peer facilitators
-- A Peer Facilitator is a student account that a counselor approved. They
-- get no counselor access: no alerts, appointments, notes or other chats.
create table if not exists public.peer_facilitators (
  user_id       uuid primary key references public.profiles (id) on delete cascade,
  display_name  text not null default '',
  bio           text not null default '' check (char_length(bio) <= 300),
  active        boolean not null default true,
  added_by      uuid references public.profiles (id) on delete set null,
  created_at    timestamptz not null default now()
);
alter table public.peer_facilitators enable row level security;
drop policy if exists "peers: directory" on public.peer_facilitators;
create policy "peers: directory" on public.peer_facilitators
  for select using (
    auth.uid() is not null
    and (active or user_id = auth.uid() or public.is_counselor())
  );
drop policy if exists "peers: counselors manage" on public.peer_facilitators;
create policy "peers: counselors manage" on public.peer_facilitators
  for all using (public.is_counselor())
  with check (public.is_counselor() and added_by = auth.uid());

-- Only students can be peers; the shown name comes from their profile.
create or replace function public.fill_peer_name()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  select full_name into new.display_name from public.profiles
   where id = new.user_id and role = 'student';
  if not found then raise exception 'Only students can be Peer Facilitators'; end if;
  return new;
end;
$$;
drop trigger if exists peer_facilitators_name on public.peer_facilitators;
create trigger peer_facilitators_name before insert or update on public.peer_facilitators
  for each row execute function public.fill_peer_name();

create or replace function public.is_active_peer(p_user uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.peer_facilitators where user_id = p_user and active);
$$;
revoke all on function public.is_active_peer(uuid) from public, anon;
grant execute on function public.is_active_peer(uuid) to authenticated;

create table if not exists public.peer_threads (
  id               uuid primary key default gen_random_uuid(),
  student_id       uuid not null references public.profiles (id) on delete cascade,
  peer_id          uuid not null references public.profiles (id) on delete cascade,
  student_name     text not null default '',
  peer_name        text not null default '',
  last_message_at  timestamptz not null default now(),
  created_at       timestamptz not null default now(),
  unique (student_id, peer_id),
  check (student_id <> peer_id)
);

create or replace function public.fill_peer_thread_names()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  select full_name into new.student_name from public.profiles where id = new.student_id;
  select full_name into new.peer_name from public.profiles where id = new.peer_id;
  return new;
end;
$$;
drop trigger if exists peer_threads_names on public.peer_threads;
create trigger peer_threads_names before insert on public.peer_threads
  for each row execute function public.fill_peer_thread_names();

alter table public.peer_threads enable row level security;
-- A peer whose approval was removed loses access right away. Counselors
-- don't read peer chats; a peer brings concerns to them (peer_escalate).
drop policy if exists "peer threads: members" on public.peer_threads;
create policy "peer threads: members" on public.peer_threads
  for select using (
    student_id = auth.uid()
    or (peer_id = auth.uid() and public.is_active_peer(auth.uid()))
  );
drop policy if exists "peer threads: student opens" on public.peer_threads;
create policy "peer threads: student opens" on public.peer_threads
  for insert with check (
    student_id = auth.uid() and public.is_active_peer(peer_id)
  );

create table if not exists public.peer_messages (
  id          uuid primary key default gen_random_uuid(),
  thread_id   uuid not null references public.peer_threads (id) on delete cascade,
  sender_id   uuid not null references public.profiles (id),
  body        text not null check (char_length(body) between 1 and 4000),
  created_at  timestamptz not null default now()
);
create index if not exists peer_messages_thread_idx
  on public.peer_messages (thread_id, created_at);
alter table public.peer_messages enable row level security;
-- The subqueries below are themselves limited by peer_threads' policy.
drop policy if exists "peer messages: members read" on public.peer_messages;
create policy "peer messages: members read" on public.peer_messages
  for select using (
    exists (select 1 from public.peer_threads t where t.id = thread_id)
  );
drop policy if exists "peer messages: members send" on public.peer_messages;
create policy "peer messages: members send" on public.peer_messages
  for insert with check (
    sender_id = auth.uid()
    and exists (
      select 1 from public.peer_threads t
       where t.id = thread_id and public.is_active_peer(t.peer_id))
  );

create or replace function public.bump_peer_thread()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  update public.peer_threads set last_message_at = new.created_at
   where id = new.thread_id;
  return new;
end;
$$;
drop trigger if exists peer_messages_bump on public.peer_messages;
create trigger peer_messages_bump after insert on public.peer_messages
  for each row execute function public.bump_peer_thread();

-- A peer who is worried about a student alerts the Guidance Office.
create or replace function public.peer_escalate(p_thread uuid, p_note text)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  sid uuid;
begin
  select student_id into sid from public.peer_threads
   where id = p_thread and peer_id = auth.uid()
     and public.is_active_peer(auth.uid());
  if sid is null then
    raise exception 'Not your conversation';
  end if;
  insert into public.crisis_alerts (student_id, source, excerpt)
  values (sid, 'peer', nullif(left(btrim(coalesce(p_note, '')), 500), ''));
end;
$$;
revoke all on function public.peer_escalate(uuid, text) from public, anon;
grant execute on function public.peer_escalate(uuid, text) to authenticated;

-- ================================================================ realtime
do $$
declare t text;
begin
  foreach t in array array[
    'office_settings', 'counselor_hours', 'counselor_blocks',
    'student_assignments', 'referrals', 'crisis_alert_events',
    'record_access_log', 'handoff_requests', 'peer_facilitators',
    'peer_threads', 'peer_messages'
  ]
  loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;
