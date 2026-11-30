# Crisis alert emails

Emails counselors when a crisis alert arrives and the Guidance Office app is
closed. The email never contains the student's name or message.

Until this is set up, counselors are only notified while the app is open in a
browser tab.

## Before you start

Run `supabase/migrations/20261130000000_counselor_office.sql`.

Create a Resend account (resend.com) and verify a sender domain. Resend's
test sender only delivers to your own address.

## Steps

1. Choose a long random secret, for example with `openssl rand -hex 32`.
2. Save the settings in Supabase:

   ```bash
   supabase secrets set RESEND_API_KEY=... WEBHOOK_SECRET=... \
     ALERT_FROM="ChatConnect <alerts@your-domain>" \
     APP_URL=https://your-guidance-office-site
   ```

3. Deploy the function. It checks the secret itself, so JWT checking is off:

   ```bash
   supabase functions deploy notify-crisis-alert --no-verify-jwt
   ```

4. In the Supabase dashboard, open Database → Webhooks → Create:
   - Table `crisis_alerts`, event **Insert**
   - Type: HTTP Request, POST, to
     `https://YOUR-PROJECT.supabase.co/functions/v1/notify-crisis-alert`
   - Add the header `x-webhook-secret` with your secret

## Test it

Sign in as a test student, send Kai a crisis phrase, and check that each
counselor gets an email. Failures show in Edge Functions → Logs.

Email can be late or land in spam. It does not replace someone watching the
inbox during office hours.
