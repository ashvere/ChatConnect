-- ChatConnect: students can log in with Google (any Google account).
-- Run after 20261202000000_account_deletion.sql. Safe to run again.
--
-- Google gives a name and email only. This saves the school ID, gender and
-- birthday the "Complete your profile" screen asks for. The school ID can be
-- set once; after that only an administrator can change it.

create or replace function public.complete_my_profile(
  p_full_name   text,
  p_student_id  text,
  p_gender      text,
  p_birthday    date
)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_name   text := btrim(coalesce(p_full_name, ''));
  v_id     text := upper(btrim(coalesce(p_student_id, '')));
  v_gender text := lower(btrim(coalesce(p_gender, '')));
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  if char_length(v_name) < 2 or char_length(v_name) > 80 then
    raise exception 'Name must be 2 to 80 characters';
  end if;
  if v_id !~ '^[0-9]{4}-[0-9]{4}-[A-Z]{1,4}$' then
    raise exception 'Invalid school ID';
  end if;
  if v_gender not in ('female', 'male', 'prefer_not_to_say') then
    raise exception 'Invalid gender';
  end if;
  if p_birthday is null
     or p_birthday > current_date - interval '10 years'
     or p_birthday < current_date - interval '100 years' then
    raise exception 'Invalid birthday';
  end if;

  begin
    update public.profiles
       set full_name = v_name, student_id = v_id,
           gender = v_gender, birthday = p_birthday
     where id = auth.uid() and role = 'student'
       and coalesce(student_id, '') = '';
  exception when unique_violation then
    raise exception 'SCHOOL_ID_TAKEN';
  end;
  if not found then
    raise exception 'PROFILE_COMPLETE';
  end if;
end;
$$;

revoke all on function public.complete_my_profile(text, text, text, date)
  from public, anon;
grant execute on function public.complete_my_profile(text, text, text, date)
  to authenticated;
