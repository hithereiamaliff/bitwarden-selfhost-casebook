# The deployment runbook, as run

Every step below was run on 26 November 2026, deploying Bitwarden 2026.11.0 with the **standard install** onto a Debian 12 server (Docker 29.9, 16 GB of RAM) that already ran about 35 other containers behind Traefik. Where a step wasn't run, it says so.

It's a lab, set up so that nothing about it is public:
- Bitwarden listens only on `127.0.0.1`.
- Its name, `vault.casebook.test`, uses the `.test` domain that's reserved for testing.
- Its certificate comes from a private certificate authority.

Every test reaches it with `curl --resolve` or Docker's `--add-host`.

## 0. Before you start

- **Use the standard install for a business.** Bitwarden's docs say Lite "is intended for personal use and home-labs, not for use in business contexts".
- **Sizing,** from the docs: at least 2 GB of RAM (4 GB recommended), 12 GB of storage (25 GB recommended), and Docker Engine 26 or later with Compose.
- **An installation ID and key:** free from https://bitwarden.com/host (it asks only for an email address). Treat the key as a secret.
- **On a shared host, check two things first:**
  - **Ports 80 and 443.** Here Traefik held them, so Bitwarden moved to other ports (step 4).
  - **The project name.** Bitwarden's Compose project is named `docker`, after its folder, `bwdata/docker`. Its stop and restart run `docker compose down` for that whole project. So run `docker compose ls` and make sure nothing else is called `docker`. Here, the self-hosted Supabase was `supabase`, so there was no clash.

## 1. A service account and folder

These follow the docs' "Create Bitwarden local user & directory". The account here has no password, since a service account doesn't need to log in.

```bash
adduser --disabled-password --gecos 'Bitwarden' bitwarden
usermod -aG docker bitwarden
mkdir /opt/bitwarden-casebook && chmod 700 /opt/bitwarden-casebook
chown bitwarden:bitwarden /opt/bitwarden-casebook
```

Everything after this runs as the `bitwarden` user. The docs warn: "Do not install Bitwarden as root, as you will encounter issues during installation."

## 2. Certificates from a private CA

`lab/make-ca.sh` makes a test CA and a server certificate for `vault.casebook.test`. The important detail is the order inside `certificate.crt`: the server certificate first, then the CA, as the docs require.

## 3. Run the installer

```bash
curl -Lso bitwarden.sh "https://func.bitwarden.com/api/dl/?app=self-host&platform=linux" && chmod 700 bitwarden.sh
./bitwarden.sh install
```

| Prompt | Answer given |
|---|---|
| Domain name | `vault.casebook.test` |
| Use Let's Encrypt? | `n` (the lab isn't reachable from the internet) |
| Database name | Enter, for the default `vault` |
| Installation ID, installation key | From bitwarden.com/host |
| Region (US/EU) | `US` |
| Do you have a SSL certificate to use? | `y` |
| Is this a trusted SSL certificate (requires ca.crt)? | `y` |

The installer ended with "Installation complete". Before starting it, copy `certificate.crt`, `private.key` and `ca.crt` into `./bwdata/ssl/vault.casebook.test/`.

## 4. Before the first start: `config.yml`

The defaults would publish nginx on ports 80 and 443. In `./bwdata/config.yml`, these were changed:

```yaml
url: https://vault.casebook.test:18443
http_port: 127.0.0.1:18080
https_port: 127.0.0.1:18443
```

Then `./bitwarden.sh rebuild`, which reported "Updated globalSettings__baseServiceUri__vault to match value in config.yml".

The port settings accept an IP address as well as a port. The generated `docker-compose.yml` then publishes `'127.0.0.1:18443:8443'`, so nothing listens on the public interface.

Two other settings come up in the cases:
- `nginx_header_content_security_policy` (case 03)
- `real_ips`, for a reverse proxy in front

## 5. `global.override.env`

- **Email.** The installer leaves `globalSettings__mail__smtp__host=REPLACE`. Bitwarden treats `REPLACE` as "not set", and uses a mail service that drops every message without an error. That's case 02, so set a real mail server.
  - In the lab, the mail server was Mailpit, a local test server. It joined Bitwarden's stack through `./bwdata/docker/docker-compose.override.yml`, which the installer's own script picks up automatically.
- **Admin access.** `adminSettings__admins=admin@casebook.test` gives that address access to the System Administrator Portal.
- **Apply the changes** with `./bitwarden.sh restart`.

## 6. Start, and check

```bash
./bitwarden.sh start
```

It reported "Bitwarden is up and running!", and all 11 containers (`bitwarden-admin` to `bitwarden-web`) became healthy. Then `bwcheck`:

```text
python3 bwcheck.py https://vault.casebook.test:18443 --resolve 127.0.0.1 --cacert pki/ca.crt --bwdata bwdata

[OK] config.yml's url matches
[OK] The installation ID and key are set
[OK] SMTP is set to mailpit:1025
[OK] All 11 bitwarden- containers are up
[INFO] nginx 1.31.9 is running in bitwarden-nginx
[OK] The certificate verifies against the CA in pki/ca.crt (TLSv1.3)
[OK] The certificate is valid for another 29 days
[INFO] The server sends 2 certificates in its chain
[OK] The web vault answers
[OK] The security headers are present
[OK] All 5 services answer: API, Identity, Notifications, Icons, Events
[INFO] Server version 2026.11.0
[OK] The URLs the server advertises match the address you used

No blocking problems found.
```

(This is shortened; the full output is in the README.)

## 7. Backups

- **Nightly:** standard installs back up the database every night while the `mssql` container runs, and keep the backups for 30 days in `./bwdata/mssql/backups`. Lite doesn't.
- **On demand,** run and checked here:

  ```bash
  docker exec -i bitwarden-mssql /backup-db.sh
  ```

  It printed "BACKUP DATABASE successfully processed 1450 pages", and wrote `vault_FULL_20261126_064203.BAK` (11.9 MB).
- **The rest of `./bwdata`:** the docs also advise backing it up, especially `env`, `core/attachments`, `mssql/data` and `core/aspnet-dataprotection`.
- **Restore:** this goes through `sqlcmd` inside the `mssql` container, following https://bitwarden.com/help/backup-on-premise/ . It wasn't run in this lab.

## 8. Updates

```bash
./bitwarden.sh updateself && ./bitwarden.sh update
```

Not run here: the lab was already on the newest release. After an update, check the version running inside the container, not just the image tag. `bwcheck --bwdata` reports the nginx version: 1.31.9 is the build carrying the 19 November nginx security fix.

## 9. Tear down

`lab/teardown.sh`, as root. It asks first. It stops the stack and removes the containers, the lab folder (database and backups included) and the `bitwarden` account. Images are only removed if you pass `--images`.
