-- ChatConnect: limits on chatting with Kai, used by the kai-chat Edge Function.
-- Run after 20261203000000_google_login.sql. Safe to run again.
--
-- Only signed-in students may use Kai, and each one gets a daily and a
-- per-minute number of messages, so the Gemini key can't be used up by one
-- account or by someone outside the app. Crisis messages are answered by the
-- Edge Function before this check, so a student in crisis is never refused.

create table if not exists public.kai_usage (
  user_id      uuid primary key references auth.users (id) on delete cascade,
  day          date        not null,
  day_count    integer     not null default 0,
  minute_start timestamptz not null,
  minute_count integer     not null default 0
);

-- No policies: only kai_take_message below reads or writes it.
alter table public.kai_usage enable row level security;

-- Counts one message for the signed-in student. Returns:
--   'ok'          allowed
--   'signed_out'  no valid sign-in
--   'not_student' a counselor or other account
--   'minute'      too many messages this minute
--   'daily'       daily limit reached (resets at midnight, Philippine time)
create or replace function public.kai_take_message()
returns text
language plpgsql security definer set search_path = public
as $$
declare
  c_daily   constant integer := 100;
  c_minute  constant integer := 10;
  v_today   date := (now() at time zone 'Asia/Manila')::date;
  v_row     public.kai_usage%rowtype;
begin
  if auth.uid() is null then
    return 'signed_out';
  end if;
  if not exists (
    select 1 from public.profiles where id = auth.uid() and role = 'student'
  ) then
    return 'not_student';
  end if;

  insert into public.kai_usage (user_id, day, minute_start)
  values (auth.uid(), v_today, now())
  on conflict (user_id) do nothing;

  select * into v_row from public.kai_usage
   where user_id = auth.uid() for update;

  if v_row.day <> v_today then
    v_row.day := v_today;
    v_row.day_count := 0;
  end if;
  if v_row.minute_start < now() - interval '1 minute' then
    v_row.minute_start := now();
    v_row.minute_count := 0;
  end if;

  if v_row.day_count >= c_daily then
    update public.kai_usage set day = v_row.day, day_count = v_row.day_count,
      minute_start = v_row.minute_start, minute_count = v_row.minute_count
     where user_id = auth.uid();
    return 'daily';
  end if;
  if v_row.minute_count >= c_minute then
    update public.kai_usage set day = v_row.day, day_count = v_row.day_count,
      minute_start = v_row.minute_start, minute_count = v_row.minute_count
     where user_id = auth.uid();
    return 'minute';
  end if;

  update public.kai_usage
     set day = v_row.day, day_count = v_row.day_count + 1,
         minute_start = v_row.minute_start,
         minute_count = v_row.minute_count + 1
   where user_id = auth.uid();
  return 'ok';
end;
$$;

revoke all on function public.kai_take_message() from public, anon;
grant execute on function public.kai_take_message() to authenticated;
