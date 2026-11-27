-- ChatConnect: record which Terms of Care version each student agreed to.
-- Run after 20261126010000_edit_own_profile.sql.
--
-- The student app shows the Terms screen before Create Account and sends
-- the agreed version in sign-up metadata; handle_new_user copies it here.
-- Students whose terms_version differs from the app's current version
-- (older accounts, or after the terms change) are asked to agree again on
-- login, which calls accept_terms().

alter table public.profiles
  add column if not exists terms_version     text,
  add column if not exists terms_accepted_at timestamptz;

-- Same as 20261112000000_student_signup_details.sql, plus the terms fields.
-- Role is still never read from metadata: every sign-up is a student.
create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  meta  jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  g     text  := lower(nullif(meta ->> 'gender', ''));
  terms text  := left(nullif(btrim(meta ->> 'terms_version'), ''), 32);
  bday  date;
begin
  begin
    bday := nullif(meta ->> 'birthday', '')::date;
  exception when others then
    bday := null; -- ignore a malformed date rather than block the sign-up
  end;

  insert into public.profiles (
    id, email, full_name, student_id, course, gender, birthday,
    terms_version, terms_accepted_at
  )
  values (
    new.id,
    new.email,
    coalesce(nullif(meta ->> 'full_name', ''), split_part(new.email, '@', 1)),
    nullif(upper(trim(meta ->> 'student_id')), ''),
    meta ->> 'course',
    case when g in ('female', 'male', 'prefer_not_to_say') then g end,
    bday,
    terms,
    case when terms is not null then now() end
  );
  return new;
end;
$$;

-- Lets a signed-in user record that they agreed to a Terms version.
-- profiles has no UPDATE policy, so this is the only way to change it.
create or replace function public.accept_terms(p_version text)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v text := btrim(coalesce(p_version, ''));
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  if char_length(v) < 1 or char_length(v) > 32 then
    raise exception 'Invalid terms version';
  end if;

  update public.profiles
     set terms_version     = v,
         terms_accepted_at = now()
   where id = auth.uid();
end;
$$;

revoke all on function public.accept_terms(text) from public;
grant execute on function public.accept_terms(text) to authenticated;
