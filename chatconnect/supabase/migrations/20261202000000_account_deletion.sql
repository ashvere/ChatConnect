-- ChatConnect: students ask for their account to be deleted from the app.
-- Run after 20261201000000_counselor_workflow.sql, before deploying the apps
-- that use it. Safe to run again.
--
-- The app does not erase the account itself: the Guidance Office first checks
-- for open crisis alerts and records it must keep. An administrator then runs
--   select public.delete_student_account('student@wvsu.edu.ph');
-- in the SQL editor.

create table if not exists public.account_deletion_requests (
  student_id    uuid primary key references public.profiles (id) on delete cascade,
  requested_at  timestamptz not null default now()
);
alter table public.account_deletion_requests enable row level security;
drop policy if exists "deletion: own or counselor" on public.account_deletion_requests;
create policy "deletion: own or counselor" on public.account_deletion_requests
  for select using (student_id = auth.uid() or public.is_counselor());
-- No write policies: only the functions below change this table.

-- Mood check-ins are erased right away; nobody else uses them.
create or replace function public.request_account_deletion()
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not exists (
    select 1 from public.profiles where id = auth.uid() and role = 'student'
  ) then
    raise exception 'Not a student account';
  end if;
  insert into public.account_deletion_requests (student_id)
  values (auth.uid()) on conflict do nothing;
  delete from public.mood_entries where student_id = auth.uid();
end;
$$;
revoke all on function public.request_account_deletion() from public, anon;
grant execute on function public.request_account_deletion() to authenticated;

create or replace function public.cancel_account_deletion()
returns void
language sql security definer set search_path = public
as $$
  delete from public.account_deletion_requests where student_id = auth.uid();
$$;
revoke all on function public.cancel_account_deletion() from public, anon;
grant execute on function public.cancel_account_deletion() to authenticated;

-- Administrators only (SQL editor). Erases the student and all their records.
create or replace function public.delete_student_account(p_email text)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  sid uuid;
begin
  select id into sid from public.profiles
   where lower(email) = lower(btrim(p_email)) and role = 'student';
  if sid is null then raise exception 'No student account with that email'; end if;
  if not exists (
    select 1 from public.account_deletion_requests where student_id = sid
  ) then
    raise exception 'This student has not asked for deletion';
  end if;
  if exists (
    select 1 from public.crisis_alerts where student_id = sid and status <> 'resolved'
  ) then
    raise exception 'This student has an open crisis alert';
  end if;
  delete from public.counselor_messages m using public.counselor_threads t
   where m.thread_id = t.id and t.student_id = sid;
  delete from public.peer_messages m using public.peer_threads t
   where m.thread_id = t.id and sid in (t.student_id, t.peer_id);
  delete from auth.users where id = sid;
end;
$$;
revoke all on function public.delete_student_account(text) from public, anon, authenticated;

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'account_deletion_requests'
  ) then
    alter publication supabase_realtime add table public.account_deletion_requests;
  end if;
end $$;
