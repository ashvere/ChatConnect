"""Checks a Gmail address + app password by emailing yourself.

Run it in your own terminal. The password is hidden and never saved.
"""

import getpass
import smtplib
import ssl
from email.message import EmailMessage

user = input("Gmail address: ").strip()
password = getpass.getpass("App password (hidden while typing): ")
if any(c.isspace() for c in password):
    print("Note: it has spaces. Paste it into Supabase WITHOUT spaces.")
password = "".join(password.split())
print(f"App password length: {len(password)} (should be 16)")

msg = EmailMessage()
msg["From"] = user
msg["To"] = user
msg["Subject"] = "ChatConnect SMTP test"
msg.set_content("The Gmail address and app password work.")

try:
    with smtplib.SMTP_SSL(
        "smtp.gmail.com", 465, timeout=20, context=ssl.create_default_context()
    ) as server:
        server.login(user, password)
        server.send_message(msg)
except smtplib.SMTPAuthenticationError as e:
    print(f"WRONG LOGIN ({e.smtp_code}): the address or app password is not accepted.")
except smtplib.SMTPException as e:
    print(f"LOGIN OK OR UNKNOWN, SENDING FAILED: {type(e).__name__}: {e}")
except OSError as e:
    print(f"COULD NOT CONNECT: {e}")
else:
    print("WORKS: check that inbox. Use these same details in Supabase.")
