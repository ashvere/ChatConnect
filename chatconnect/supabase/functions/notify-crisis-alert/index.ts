// Emails every counselor when a crisis alert arrives, so they know even when
// the Guidance Office web app is closed. Called by a Supabase Database
// Webhook on INSERT into crisis_alerts. Setup: docs/CRISIS_EMAIL_SETUP.md.
//
// The email never says who the student is or what they wrote: email is not
// private enough for that. Counselors sign in to see it.

const env = (name: string) => Deno.env.get(name) ?? "";

function sameSecret(a: string, b: string): boolean {
  if (b.length === 0 || a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (
    !sameSecret(req.headers.get("x-webhook-secret") ?? "", env("WEBHOOK_SECRET"))
  ) {
    return new Response("forbidden", { status: 403 });
  }
  const payload = await req.json().catch(() => null);
  if (payload?.type !== "INSERT" || payload?.table !== "crisis_alerts") {
    return new Response("ignored");
  }

  // SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided by Supabase.
  const key = env("SUPABASE_SERVICE_ROLE_KEY");
  const res = await fetch(
    `${env("SUPABASE_URL")}/rest/v1/profiles?role=eq.counselor&select=email`,
    { headers: { apikey: key, Authorization: `Bearer ${key}` } },
  );
  if (!res.ok) return new Response("profiles failed", { status: 502 });
  const emails = ((await res.json()) as { email: string }[])
    .map((p) => p.email)
    .filter((e) => e);
  if (emails.length === 0) return new Response("no counselors");

  const urgent = payload.record?.source !== "ai";
  const url = env("APP_URL");
  // One email per counselor, so addresses aren't shared between them.
  const results = await Promise.all(
    emails.map((to) =>
      fetch("https://api.resend.com/emails", {
        method: "POST",
        headers: {
          Authorization: `Bearer ${env("RESEND_API_KEY")}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          from: env("ALERT_FROM"),
          to: [to],
          subject: urgent
            ? "URGENT: new ChatConnect crisis alert"
            : "New ChatConnect crisis alert",
          text:
            "A new crisis alert is waiting in the ChatConnect Guidance Office " +
            `app.\n\nSign in to see it and respond: ${url}\n`,
        }),
      }).then((r) => r.ok).catch(() => false)
    ),
  );
  const failed = results.filter((ok) => !ok).length;
  if (failed > 0) console.error(`${failed} of ${emails.length} emails failed`);
  return new Response("sent", { status: failed === emails.length ? 502 : 200 });
});
