# Putting Kai online (Supabase Edge Function)

Kai runs as the `kai-chat` Edge Function in the Supabase project, so students
can chat with Kai from anywhere — no computer, USB cable or Python server.
The Gemini key is stored as a Supabase secret, never in the app.

Limits built in:

| Limit | Where |
|---|---|
| Only signed-in **students** can use Kai | `kai_take_message()` (migration) |
| 100 messages per student per day (resets at midnight, PH time) | same |
| 10 messages per student per minute | same |
| Message ≤ 2000 characters, last 20 turns of history | `index.ts` |
| Wellbeing and ChatConnect topics only; homework, code, trivia etc. refused | `SYSTEM_PROMPT` in `kai_data.ts` |
| Crisis words → SOS reply at once, **before** any limit | `index.ts` |

To change the daily or per-minute numbers, edit `c_daily` / `c_minute` in the
migration and run it again.

## One-time setup

Run from the `chatconnect` folder.

1. **Database limits.** In Supabase → SQL Editor, paste and run
   `supabase/migrations/20261207000000_kai_usage_limit.sql`.

2. **Log in and link the project** (opens the browser once):

   ```
   npx supabase login
   npx supabase link --project-ref gytkvnwieyaqjpolvreu
   ```

3. **Gemini key** (the same key as in `kai-backend/.env`):

   ```
   npx supabase secrets set GEMINI_API_KEY=your-key GEMINI_MODEL=gemini-3.5-flash-lite
   ```

4. **Deploy:**

   ```
   npx supabase functions deploy kai-chat --no-verify-jwt
   ```

   `--no-verify-jwt` is needed: the function checks the sign-in itself
   through `kai_take_message()`.

5. **Point the app at it.** In `chatconnect/.env`:

   ```
   KAI_BACKEND_URL=https://gytkvnwieyaqjpolvreu.supabase.co/functions/v1
   ```

   Then rebuild the app (`flutter run`).

## Checking it

- `https://gytkvnwieyaqjpolvreu.supabase.co/functions/v1/kai-chat/health`
  should show `{"status":"ok", ...}`.
- Errors: Supabase → Edge Functions → kai-chat → Logs. The logs never
  contain students' messages.

## Local Python server

`kai-backend/` still works for development (set `KAI_BACKEND_URL` back to
`http://127.0.0.1:8000`), but it has no sign-in check or message limits.
Students should always use the online function. If you change Kai's prompt
or crisis words, change both `kai-backend/main.py` and
`supabase/functions/kai-chat/kai_data.ts`.
