# 04. "Bitwarden Lite stopped writing logs after 2026.11.0" (issue #8965)

**Kind:** two separate problems in one report, both reproduced:
- **A change in Lite 2026.11.0:** the daily service logs no longer reach the data volume.
- **A start-up crash** when a setting Lite already sets is given in different capitals.

The issue is open as [#8965](https://github.com/bitwarden/server/issues/8965) since 21 Nov 2026.

## The question

> After updating Bitwarden Lite to 2026.11.0, logs aren't written any more. No new log files appear. There's also an "Item has already been added" exception in the container output, though it seems unrelated.

## The reply I'd send

> Hi! Thanks for the detailed report. There are two things going on.
>
> **The logs.**
> - Since 2026.11.0, Lite no longer writes the daily service logs (`api-YYYYMMDD.log` and the others) to `/etc/bitwarden/logs` on your data volume. It writes them only inside the container, in `/var/log/bitwarden/`.
> - For now you can read them with `docker exec <container> ls /var/log/bitwarden`, or copy them out with `docker cp`. Note they're lost when the container is replaced.
> - I've passed this on, because it looks like a change rather than something in your settings: a container with only the required settings behaves the same way.
>
> **The exception.**
> - Two of your settings are written in capitals: `GLOBALSETTINGS__BASESERVICEURI__VAULT` and `GLOBALSETTINGS__LOGROLLBYSIZELIMIT`. Lite already sets both itself, as `globalSettings__baseServiceUri__vault` and `globalSettings__logRollBySizeLimit`.
> - On Linux, those are different names, so the container ends up with both. Lite's start-up step then merges them, ignoring case, and stops with "Item has already been added".
> - Use the spelling from Lite's `settings.env` template (`globalSettings__...`), and the exception goes away.

## What the run showed

Five Lite containers ran side by side for two minutes, all with SQLite and the same installation ID ([transcript.md](transcript.md)):

| Run | Daily logs on the data volume | Logs inside the container | Start-up crash |
|---|---|---|---|
| 2026.10.1, minimum settings | 5 files (`admin`, `api`, `icons`, `identity`, `notifications`) | 8 | none |
| 2026.11.0, minimum settings | none | 8 | none |
| 2026.11.0 + `GLOBALSETTINGS__BASESERVICEURI__VAULT` | none | 8 | `Key in dictionary: 'globalsettings__baseserviceuri__vault'` |
| 2026.11.0 + `GLOBALSETTINGS__LOGROLLBYSIZELIMIT` | none | 8 | `Key in dictionary: 'globalsettings__logrollbysizelimit'` |
| 2026.11.0 + `globalSettings__baseServiceUri__vault` (Lite's spelling) | none | 8 | none |

**Also checked, outside the transcript:**
- **The images' own logging settings are the same in both versions:** `globalSettings__logDirectoryByProject=false` and `globalSettings__logRollBySizeLimit=1073741824`. Neither the start-up script nor the app settings mention a log folder, so the change seems to be in the services themselves.
- **Lite's start-up script exports `globalSettings__baseServiceUri__vault`** itself (line 23 of `/entrypoint.sh`), which is where the duplicate comes from.

## A note for the team

**For engineering, on #8965:**
- Lite 2026.11.0 doesn't write the per-service daily logs to `/etc/bitwarden/logs` (the declared volume). 2026.10.1 does, with the same minimal settings.
- The logs now exist only in `/var/log/bitwarden` inside the container, so they don't survive an update. If that's intended, it needs a release note and a docs change. If not, it's a regression.
- The reporter's exception is a separate issue. Any `globalSettings__` variable that Lite also sets, given in different capitals, crashes the Handlebars config step at start-up with "Item has already been added". Ignoring case and letting the user's value win, or warning clearly, would avoid it.

## Run it

On the Bitwarden host, as a user in the docker group:

```bash
bash cases/04-lite-logs-stop-8965/repro.sh
```

It takes the installation ID and key from the standard install's settings, starts five Lite containers on `127.0.0.1`, and removes everything when it's done.
