-- ChatConnect: extra student details collected on the Create Account screen.
-- Run after 20261110010000_meet_links_by_counselor.sql.
--
-- Adds gender and birthday to profiles, makes the WVSU school ID unique
-- (so two accounts can't claim the same student), and teaches the
-- handle_new_user trigger to copy all three from sign-up metadata.
-- Role is still never read from metadata: every sign-up is a student.

alter table public.profiles
  add column if not exists gender   text,
  add column if not exists birthday date;

alter table public.profiles
  drop constraint if exists profiles_gender_check;
alter table public.profiles
  add constraint profiles_gender_check
  check (gender is null or gender in ('female', 'male', 'prefer_not_to_say'));

-- One account per school ID (IDs are stored upper-case).
create unique index if not exists profiles_student_id_unique
  on public.profiles (upper(student_id))
  where student_id is not null and student_id <> '';

create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  meta jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  g    text  := lower(nullif(meta ->> 'gender', ''));
  bday date;
begin
  begin
    bday := nullif(meta ->> 'birthday', '')::date;
  exception when others then
    bday := null; -- ignore a malformed date rather than block the sign-up
  end;

  insert into public.profiles (id, email, full_name, student_id, course, gender, birthday)
  values (
    new.id,
    new.email,
    coalesce(nullif(meta ->> 'full_name', ''), split_part(new.email, '@', 1)),
    nullif(upper(trim(meta ->> 'student_id')), ''),
    meta ->> 'course',
    case when g in ('female', 'male', 'prefer_not_to_say') then g end,
    bday
  );
  return new;
end;
$$;

-- Lets the Create Account screen say "this school ID already has an
-- account" before sending the sign-up. Returns only true/false.
create or replace function public.student_id_taken(p_student_id text)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.profiles
    where upper(student_id) = upper(trim(p_student_id))
  );
$$;

grant execute on function public.student_id_taken(text) to anon, authenticated;
