-- ChatConnect: Guidance Office workflow.
-- Run after 20261130000000_counselor_office.sql, before deploying the
-- counselor app that uses it. Safe to run again.
--
--   crisis_alerts   claim lock, contact log, required resolution note
--   appointments  + session mode (video, in person, chat)
--   appointment_tags / student_flags / student_office_info  (counselors only)
--   counselor_status, quick_replies, automatic assignment

-- =========================================================== crisis alerts
alter table public.crisis_alerts
  add column if not exists contact_method text,
  add column if not exists contacted_at timestamptz,
  add column if not exists resolution_note text;
alter table public.crisis_alerts drop constraint if exists crisis_alerts_contact_check;
alter table public.crisis_alerts add constraint crisis_alerts_contact_check
  check (contact_method in ('call', 'sms', 'in_person', 'chat'));

alter table public.crisis_alert_events
  add column if not exists contact_method text;

-- Only the counselor who took an alert can change it. Taking over means
-- setting handled_by to yourself. Resolving needs a note.
create or replace function public.guard_crisis_alert()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is not null then
    if new.handled_by is distinct from old.handled_by
       and new.handled_by is distinct from auth.uid() then
      raise exception 'ALERT_OWNER' using errcode = '42501';
    end if;
    if old.handled_by is not null and new.handled_by = old.handled_by
       and old.handled_by <> auth.uid() then
      raise exception 'ALERT_CLAIMED' using errcode = '42501';
    end if;
  end if;
  if new.status = 'resolved' and old.status <> 'resolved'
     and char_length(btrim(coalesce(new.resolution_note, ''))) < 10 then
    raise exception 'RESOLUTION_NOTE' using errcode = '23514';
  end if;
  return new;
end;
$$;
drop trigger if exists crisis_alerts_guard on public.crisis_alerts;
create trigger crisis_alerts_guard before update on public.crisis_alerts
  for each row execute function public.guard_crisis_alert();

-- Each contact attempt is its own line in the history, even when the
-- method and note are the same as last time.
create or replace function public.log_alert_event()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if new.status is distinct from old.status
     or new.handled_by is distinct from old.handled_by
     or new.counselor_note is distinct from old.counselor_note
     or new.resolution_note is distinct from old.resolution_note
     or new.contacted_at is distinct from old.contacted_at then
    insert into public.crisis_alert_events
      (alert_id, actor_id, status, note, contact_method)
    values (
      new.id, auth.uid(), new.status,
      case
        when new.resolution_note is distinct from old.resolution_note
          then new.resolution_note
        when new.contacted_at is distinct from old.contacted_at
          or new.counselor_note is distinct from old.counselor_note
          then new.counselor_note
      end,
      case when new.contacted_at is distinct from old.contacted_at
           then new.contact_method end
    );
  end if;
  return new;
end;
$$;

drop policy if exists "alerts: students raise own" on public.crisis_alerts;
create policy "alerts: students raise own" on public.crisis_alerts
  for insert with check (
    student_id = auth.uid() and status = 'new' and handled_by is null
    and counselor_note is null and source in ('keyword', 'ai')
    and contact_method is null and contacted_at is null
    and resolution_note is null
  );

-- ============================================================ appointments
alter table public.appointments add column if not exists session_mode text;
alter table public.appointments drop constraint if exists appointments_mode_check;
alter table public.appointments add constraint appointments_mode_check
  check (session_mode in ('video', 'in_person', 'chat'));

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
    and session_mode is null
  );

-- ================================================ counselor-only records
-- Issue tags are not on appointments because students can read those rows.
create table if not exists public.appointment_tags (
  id              uuid primary key default gen_random_uuid(),
  appointment_id  uuid not null references public.appointments (id) on delete cascade,
  tag             text not null check (char_length(tag) between 1 and 60),
  added_by        uuid not null references public.profiles (id),
  created_at      timestamptz not null default now(),
  unique (appointment_id, tag)
);

create table if not exists public.student_flags (
  id          uuid primary key default gen_random_uuid(),
  student_id  uuid not null references public.profiles (id) on delete cascade,
  label       text not null check (char_length(btrim(label)) between 1 and 60),
  added_by    uuid not null references public.profiles (id),
  created_at  timestamptz not null default now()
);
create index if not exists student_flags_student_idx on public.student_flags (student_id);

create table if not exists public.student_office_info (
  student_id  uuid primary key references public.profiles (id) on delete cascade,
  year_level  text check (char_length(year_level) <= 30),
  updated_by  uuid not null references public.profiles (id)
);

do $$
declare t text; author text;
begin
  foreach t in array array['appointment_tags', 'student_flags', 'student_office_info']
  loop
    author := case when t = 'student_office_info' then 'updated_by' else 'added_by' end;
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "counselors read" on public.%I', t);
    execute format('create policy "counselors read" on public.%I for select using (public.is_counselor())', t);
    execute format('drop policy if exists "counselors add" on public.%I', t);
    execute format('create policy "counselors add" on public.%I for insert with check (public.is_counselor() and %I = auth.uid())', t, author);
    execute format('drop policy if exists "counselors edit" on public.%I', t);
    execute format('create policy "counselors edit" on public.%I for update using (public.is_counselor()) with check (public.is_counselor() and %I = auth.uid())', t, author);
    execute format('drop policy if exists "counselors remove" on public.%I', t);
    execute format('create policy "counselors remove" on public.%I for delete using (public.is_counselor())', t);
  end loop;
end $$;

-- ======================================================== status, replies
create table if not exists public.counselor_status (
  counselor_id  uuid primary key references public.profiles (id) on delete cascade,
  status        text not null default 'online'
                check (status in ('online', 'dnd', 'offline')),
  max_students  int check (max_students between 1 and 1000),
  courses       text not null default '' check (char_length(courses) <= 500)
);
alter table public.counselor_status enable row level security;
drop policy if exists "status: counselors read" on public.counselor_status;
create policy "status: counselors read" on public.counselor_status
  for select using (public.is_counselor());
drop policy if exists "status: own" on public.counselor_status;
create policy "status: own" on public.counselor_status
  for all using (public.is_counselor() and counselor_id = auth.uid())
  with check (public.is_counselor() and counselor_id = auth.uid());

create table if not exists public.quick_replies (
  id            uuid primary key default gen_random_uuid(),
  counselor_id  uuid not null references public.profiles (id) on delete cascade,
  body          text not null check (char_length(btrim(body)) between 1 and 500),
  created_at    timestamptz not null default now()
);
alter table public.quick_replies enable row level security;
drop policy if exists "quick replies: own" on public.quick_replies;
create policy "quick replies: own" on public.quick_replies
  for all using (public.is_counselor() and counselor_id = auth.uid())
  with check (public.is_counselor() and counselor_id = auth.uid());

-- ==================================================== automatic assignment
alter table public.office_settings
  add column if not exists auto_assign text not null default 'off';
alter table public.office_settings drop constraint if exists office_auto_assign_check;
alter table public.office_settings add constraint office_auto_assign_check
  check (auto_assign in ('off', 'balanced', 'course'));

-- Gives an unassigned student to the counselor with the fewest students.
-- Skips counselors who are offline or at their limit. In 'course' mode,
-- counselors who listed the student's course come first.
create or replace function public.auto_assign_student(p_student uuid)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  how text;
  v_course text;
  chosen uuid;
begin
  select auto_assign into how from public.office_settings where id = 1;
  if coalesce(how, 'off') = 'off' then return; end if;
  if exists (select 1 from public.student_assignments where student_id = p_student) then
    return;
  end if;
  select lower(coalesce(p.course, '')) into v_course
    from public.profiles p where p.id = p_student and p.role = 'student';
  if not found then return; end if;
  perform pg_advisory_xact_lock(hashtextextended('auto_assign', 0));
  select c.id into chosen
    from public.profiles c
    left join public.counselor_status s on s.counselor_id = c.id
    cross join lateral (
      select count(*) n from public.student_assignments a where a.counselor_id = c.id
    ) load
   where c.role = 'counselor'
     and coalesce(s.status, 'online') <> 'offline'
     and (s.max_students is null or load.n < s.max_students)
   order by
     (how = 'course' and exists (
        select 1 from unnest(string_to_array(coalesce(s.courses, ''), ',')) as t(k)
         where btrim(k) <> '' and position(lower(btrim(k)) in v_course) > 0)) desc,
     load.n, random()
   limit 1;
  if chosen is null then return; end if;
  insert into public.student_assignments (student_id, counselor_id, assigned_by)
  values (p_student, chosen, chosen)
  on conflict (student_id) do nothing;
end;
$$;
revoke all on function public.auto_assign_student(uuid) from public, anon, authenticated;

create or replace function public.auto_assign_trigger()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if tg_table_name = 'counselor_messages' then
    if not new.is_auto and exists (
      select 1 from public.counselor_threads
       where id = new.thread_id and student_id = new.sender_id) then
      perform public.auto_assign_student(new.sender_id);
    end if;
  else
    perform public.auto_assign_student(new.student_id);
  end if;
  return new;
exception when others then
  -- Assigning must never stop a message, request or alert from saving.
  raise warning 'auto assign failed: %', sqlerrm;
  return new;
end;
$$;
drop trigger if exists counselor_messages_assign on public.counselor_messages;
create trigger counselor_messages_assign after insert on public.counselor_messages
  for each row execute function public.auto_assign_trigger();
drop trigger if exists appointments_assign on public.appointments;
create trigger appointments_assign after insert on public.appointments
  for each row execute function public.auto_assign_trigger();
drop trigger if exists crisis_alerts_assign on public.crisis_alerts;
create trigger crisis_alerts_assign after insert on public.crisis_alerts
  for each row execute function public.auto_assign_trigger();

-- ================================================================ realtime
do $$
declare t text;
begin
  foreach t in array array[
    'appointment_tags', 'student_flags', 'student_office_info',
    'counselor_status', 'quick_replies'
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
