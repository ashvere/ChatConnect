-- Mood check-ins (dashboard emoji row, check-in sheet, home screen widget).
-- Feeds the Insights mood trend, the check-in streak and the mood score.
--
-- Private to the student: only they can read, add or delete their own
-- entries. Counselors have no access, so students can check in honestly.
-- Rows are never edited; a new check-in is a new row.

create table if not exists public.mood_entries (
  id          uuid primary key default gen_random_uuid(),
  student_id  uuid not null default auth.uid()
              references public.profiles (id) on delete cascade,
  mood_label  text not null
              check (mood_label in ('Happy', 'Okay', 'Sad', 'Angry', 'Anxious')),
  mood_emoji  text not null check (char_length(mood_emoji) <= 16),
  note        text check (char_length(note) <= 280),
  created_at  timestamptz not null default now()
);
create index if not exists mood_entries_student_time_idx
  on public.mood_entries (student_id, created_at desc);

alter table public.mood_entries enable row level security;

drop policy if exists "mood_entries: read own" on public.mood_entries;
create policy "mood_entries: read own" on public.mood_entries
  for select using (student_id = auth.uid());

drop policy if exists "mood_entries: add own" on public.mood_entries;
create policy "mood_entries: add own" on public.mood_entries
  for insert with check (student_id = auth.uid());

drop policy if exists "mood_entries: delete own" on public.mood_entries;
create policy "mood_entries: delete own" on public.mood_entries
  for delete using (student_id = auth.uid());
