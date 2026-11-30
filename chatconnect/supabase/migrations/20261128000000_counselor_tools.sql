-- ChatConnect: counselor tools — private session notes, cancelling and
-- rescheduling appointments.
-- Run after 20261126020000_terms_acceptance.sql. Safe to run again.

-- ------------------------------------------------------------ appointments
-- New status: a confirmed session the Guidance Office cancelled.
alter table public.appointments
  drop constraint if exists appointments_status_check;
alter table public.appointments
  add constraint appointments_status_check
  check (status in ('pending', 'confirmed', 'declined', 'cancelled'));

-- Google Calendar event id, so the counselor app can move or cancel the
-- event (and Google emails the student the change).
alter table public.appointments
  add column if not exists calendar_event_id text;

-- Students' requests still can't carry counselor-only fields.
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
  );

-- ----------------------------------------------------------- session_notes
-- Private clinical notes. Only counselors can read them; students have no
-- policy at all, so they can never see, add or change a note (not even
-- notes about themselves). Any counselor can read (shared caseload); only
-- the author can edit or delete their own note.
create table if not exists public.session_notes (
  id              uuid primary key default gen_random_uuid(),
  student_id      uuid not null references public.profiles (id) on delete cascade,
  appointment_id  uuid references public.appointments (id) on delete set null,
  author_id       uuid not null default auth.uid() references public.profiles (id),
  body            text not null
                  check (char_length(btrim(body)) between 1 and 20000),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
create index if not exists session_notes_student_idx
  on public.session_notes (student_id, created_at desc);

drop trigger if exists session_notes_touch on public.session_notes;
create trigger session_notes_touch before update on public.session_notes
  for each row execute function public.touch_updated_at();

alter table public.session_notes enable row level security;

drop policy if exists "session_notes: counselors read" on public.session_notes;
create policy "session_notes: counselors read" on public.session_notes
  for select using (public.is_counselor());

drop policy if exists "session_notes: counselors add" on public.session_notes;
create policy "session_notes: counselors add" on public.session_notes
  for insert with check (public.is_counselor() and author_id = auth.uid());

drop policy if exists "session_notes: author edits" on public.session_notes;
create policy "session_notes: author edits" on public.session_notes
  for update
  using (public.is_counselor() and author_id = auth.uid())
  with check (public.is_counselor() and author_id = auth.uid());

drop policy if exists "session_notes: author deletes" on public.session_notes;
create policy "session_notes: author deletes" on public.session_notes
  for delete using (public.is_counselor() and author_id = auth.uid());

-- Live updates (RLS still applies).
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'session_notes'
  ) then
    alter publication supabase_realtime add table public.session_notes;
  end if;
end $$;
