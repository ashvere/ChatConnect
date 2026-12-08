# Password reset emails

"Forgot Password?" emails the student a code that they type in the app.
Supabase's default reset email has only a link, so the code must be added once.

1. Supabase dashboard → Authentication → Email Templates → **Reset Password**.
2. Replace the body with:

   ```html
   <h2>Reset your ChatConnect password</h2>
   <p>Your code is <strong>{{ .Token }}</strong>.</p>
   <p>If you did not ask for this, you can ignore this email.</p>
   ```

3. Save.

Supabase's built-in sender only emails members of your Supabase organization,
and only a few an hour. Students get nothing until you set up your own SMTP
(Authentication → Emails → SMTP Settings).
