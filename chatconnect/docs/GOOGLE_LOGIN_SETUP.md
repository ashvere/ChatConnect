# Google login for students

Students can log in with any Google account. The first time, they agree to the
Terms of Care and enter their school ID, gender and birthday. The counselor app
keeps its own password and staff ID login.

## 1. Database

Run `supabase/migrations/20261203000000_google_login.sql`.

## 2. Google Cloud Console

Use the project that has the Google Meet web client.

- **Google Auth Platform → Clients → Create client → Android**
  - Package name: `ph.edu.wvsu.chatconnect`
  - SHA-1: from `keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android`
- Every PC that builds the app, and the Play Store release key, has its own
  SHA-1. Create one Android client for each.
- While **Audience** is in Testing, add each tester as a test user. Publish it
  before real use.

## 3. Supabase

- **Authentication → Sign In / Providers → Google**: turn it on, then enter the
  **Web** client ID and secret. The secret goes nowhere else.
- Keep **Confirm email** on for email sign-ups. Supabase links Google to an
  account with the same email, so an unconfirmed email must not count.

## 4. App

In `chatconnect/.env`, set the **Web** client ID (not the Android one):

```
GOOGLE_LOGIN_CLIENT_ID=...apps.googleusercontent.com
```

The button is hidden while this is empty.

## iPhone

Create an **iOS** client, set `GOOGLE_IOS_CLIENT_ID` in `.env`, replace
`com.googleusercontent.apps.REPLACE_ME` in `ios/Runner/Info.plist` with its
reversed client ID, and add its ID after the Web one in Supabase's Client IDs.

## "Google login is not working right now"

`[16] Account reauth failed` in the phone's log usually means the Android client
is missing, has a wrong SHA-1 or package name, or is in a different Google Cloud
project from the Web client. Check step 2.
