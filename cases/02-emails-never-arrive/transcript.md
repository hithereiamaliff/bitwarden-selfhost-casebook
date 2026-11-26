# Transcript: emails never arrive

Recorded 2026-11-26 06:31 UTC by running `repro.sh` on the lab server (Debian 12, Docker 29.9), as the `bitwarden` user. Exit code 0. Nothing here was edited by hand, except that secrets would be replaced with [redacted].

```text
=== 1. As the installer left it
  (Putting the installer's placeholders back first, so the case starts from a fresh install.)
  Restarted. bitwarden-admin is healthy.
  globalSettings__mail__replyToEmail=no-reply@vault.casebook.test
  globalSettings__mail__smtp__host=REPLACE
  globalSettings__mail__smtp__port=587
  globalSettings__mail__smtp__ssl=false
  globalSettings__mail__smtp__username=REPLACE
  The admin portal answered 302, redirecting to /admin/login?success=3
  Errors or warnings the admin service logged since the request: none
  (The installer's REPLACE counts as 'not set', so Bitwarden uses a mail service that drops every message.)

=== 2. With a test mail server in the stack
  globalSettings__mail__replyToEmail=no-reply@vault.casebook.test
  globalSettings__mail__smtp__host=mailpit
  globalSettings__mail__smtp__port=1025
  globalSettings__mail__smtp__ssl=false
  globalSettings__mail__smtp__username=
  Restarted. bitwarden-admin is healthy.
  The admin portal answered 302, redirecting to /admin/login?success=3
  Mailpit's inbox:
  1 message(s)
  To admin@casebook.test: "[Admin] Continue Logging In"
```
