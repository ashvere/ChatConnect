-- Lets a signed-in user edit their own profile from the app's Profile tab.
--
-- profiles has no UPDATE policy on purpose (a student must never be able to
-- change their role). Instead this function updates only the fields that
-- are safe to edit: full name, course, gender and birthday. School ID,
-- email and role stay as they are; the school ID is how the Guidance
-- Office identifies a student.

create or replace function public.update_my_profile(
  p_full_name text,
  p_course    text,
  p_gender    text,
  p_birthday  date
)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_name   text := btrim(coalesce(p_full_name, ''));
  v_course text := nullif(btrim(coalesce(p_course, '')), '');
  v_gender text := nullif(lower(btrim(coalesce(p_gender, ''))), '');
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  if char_length(v_name) < 2 or char_length(v_name) > 80 then
    raise exception 'Name must be 2 to 80 characters';
  end if;
  if v_course is not null and char_length(v_course) > 80 then
    raise exception 'Course must be 80 characters or fewer';
  end if;
  if v_gender is not null
     and v_gender not in ('female', 'male', 'prefer_not_to_say') then
    raise exception 'Invalid gender';
  end if;
  if p_birthday is not null
     and (p_birthday > current_date - interval '10 years'
          or p_birthday < current_date - interval '100 years') then
    raise exception 'Invalid birthday';
  end if;

  update public.profiles
     set full_name = v_name,
         course    = v_course,
         gender    = v_gender,
         birthday  = p_birthday
   where id = auth.uid();
end;
$$;

revoke all on function public.update_my_profile(text, text, text, date) from public;
grant execute on function public.update_my_profile(text, text, text, date)
  to authenticated;
