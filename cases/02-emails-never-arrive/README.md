# 02. "Verification and invitation emails never arrive"

**Kind:** configuration, but a silent failure, which makes it worth product feedback.

## The question

> We've just set up a self-hosted server. Nobody gets verification or invitation emails, and there are no errors anywhere. The admin portal even says it sent the login link.

## The reply I'd send

> Hi! That's the installer's placeholder mail settings. A new install leaves `globalSettings__mail__smtp__host=REPLACE` in `./bwdata/env/global.override.env`. Bitwarden treats `REPLACE` as "not set", and then uses a mail service that quietly drops every message, so you see no error.
>
> To fix it, set these in `./bwdata/env/global.override.env` with your mail provider's details:
>
> ```text
> globalSettings__mail__smtp__host=
> globalSettings__mail__smtp__port=
> globalSettings__mail__smtp__ssl=
> globalSettings__mail__smtp__username=
> globalSettings__mail__smtp__password=
> ```
>
> Then run `./bitwarden.sh restart`.
>
> A quick way to test: add your address to `adminSettings__admins=` in the same file and restart. Then ask the System Administrator Portal (`/admin`) for a login link. If that email arrives, the settings work.

## What the run showed

From [transcript.md](transcript.md):

- **With the installer's settings:**
  - The admin portal answered `302` and redirected to `/admin/login?success=3`: the same "sent" result as when mail works.
  - The admin service logged no error or warning at all.
- **With a test mail server:** Mailpit, added to Bitwarden's own stack through `docker-compose.override.yml`. The same request delivered "[Admin] Continue Logging In" to `admin@casebook.test`.
- **`bwcheck --bwdata`** warns about this case: "SMTP isn't configured, so verification and invitation emails can't be sent".

**Why it's silent,** from Bitwarden's source:
- [`MailDeliveryServiceCollectionExtensions.cs`](https://github.com/bitwarden/server/blob/main/src/Libraries/MailDelivery/MailDeliveryServiceCollectionExtensions.cs) registers a service that "drops mail when no provider is configured". It also says "the placeholder values SECRET and REPLACE (case-insensitive) are treated as unset" for SMTP.
- `CoreHelpers.SettingHasValue` makes the same check.

## A note for the team

A self-hosted server with no mail provider gives no sign of it anywhere. Two cheap ways to save these tickets:
- a warning line at start-up, such as "Mail delivery isn't configured: emails will be dropped"
- a notice on the System Administrator Portal

## Run it

On the Bitwarden host, as the `bitwarden` user:

```bash
bash cases/02-emails-never-arrive/repro.sh
```

It restarts Bitwarden twice, and leaves the test mail server in place.
