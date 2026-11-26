# Bitwarden self-host casebook

A self-hosted Bitwarden deployment, set up the way a business would run it, with real self-hosting questions reproduced on it and answered the way an implementation engineer would.

Built on 26 November 2026, as a work sample for Bitwarden's Implementation Engineer, Customer Support (APAC) role. It uses Bitwarden 2026.11.0, standard install, on a Debian 12 server.

## What's here

- **[RUNBOOK.md](RUNBOOK.md):** the deployment as it was run, step by step:
  - a service account, and certificates from a private CA
  - the installer's prompts and the answers given
  - binding Bitwarden to localhost on a host that already runs Traefik
  - mail, the first start, a backup, and teardown
- **[bwcheck.py](bwcheck.py):** a health check for a self-hosted server. It uses Python's standard library only, so there's nothing to install.
- **[cases/](cases/):** four questions, each reproduced on the lab server, with the reply I'd send and a transcript of the run.
- **[lab/](lab/):** `make-ca.sh` (the private CA) and `teardown.sh` (remove everything).

## The cases

| Case | The question | What the reproduction settled |
|---|---|---|
| [01](cases/01-cli-ignores-system-ca/) | We installed our CA, but the CLI still fails | Node ignores the system's CA store, so `curl` works but `bw` doesn't, until `NODE_EXTRA_CA_CERTS` is set |
| [02](cases/02-emails-never-arrive/) | Emails never arrive, and there are no errors | The installer's `REPLACE` counts as "not set", so mail is dropped silently, even though the portal reports success |
| [03](cases/03-csp-blocks-azure-blob-8966/) | Send and attachments fail with Azure Blob storage | #8966 confirmed on 2026.11.0. A custom policy in `config.yml` works around it |
| [04](cases/04-lite-logs-stop-8965/) | Lite stopped writing logs after 2026.11.0 | Two problems. The daily logs no longer reach the data volume, and capitalised settings crash the start-up step |

## What turned up along the way

These came from running things, not from reading about them:

1. **A new install drops every email without a trace.** The admin portal still says the link was sent. ([case 02](cases/02-emails-never-arrive/))
2. **Issue #8965 is two problems, not one.**
   - Lite 2026.11.0 stopped writing its daily service logs to the data volume, while 2026.10.1, with the same settings, still does.
   - Separately, any setting Lite already sets, given in capitals, crashes its start-up step. ([case 04](cases/04-lite-logs-stop-8965/))
3. **The #8966 workaround freezes the content security policy.** Later releases won't change it until the setting is removed, so it needs checking after each update. ([case 03](cases/03-csp-blocks-azure-blob-8966/))
4. **On a shared host, Bitwarden's Compose project is called `docker`.** That's taken from its folder name. Its stop and restart act on the whole project, so check that `docker compose ls` shows no other `docker`. ([runbook](RUNBOOK.md#0-before-you-start))

None of these has been reported upstream yet.

## bwcheck

```text
python3 bwcheck.py https://vault.example.com
python3 bwcheck.py https://vault.example.com --cacert ca.crt
python3 bwcheck.py https://vault.example.com:8443 --resolve 127.0.0.1 --bwdata /opt/bitwarden/bwdata
```

**It checks:**
- DNS
- the certificate: whether it verifies, and if not, why (an unknown CA, the wrong name, an expired certificate, or an incomplete chain)
- whether the web vault and the five services answer, and the server version
- whether the URLs the server advertises match the address you used
- the security headers, and whether the content security policy allows the storage you've configured
- **with `--bwdata`, on the server itself:**
  - `config.yml`
  - the settings in `global.override.env`, shown by name only, never their values
  - the containers, and the nginx version inside `bitwarden-nginx`

It exits with 1 when something blocks people from using the server.

**On the finished lab:**

```text
bwcheck report
==============
Server https://vault.casebook.test:18443

[OK] config.yml's url matches
[OK] The installation ID and key are set
[OK] SMTP is set to mailpit:1025
[INFO] 21 settings in global.override.env (9 secret ones, not shown)
[OK] All 11 bitwarden- containers are up
[INFO] nginx 1.31.9 is running in bitwarden-nginx
       After a security fix, check this rather than the image tag: pulling an update too
       early can still give the old nginx.
[INFO] Connecting to 127.0.0.1 as vault.casebook.test (--resolve)
[OK] The certificate verifies against the CA in pki/ca.crt (TLSv1.3)
     Issued by Casebook Test Root CA.
[OK] The certificate is valid for another 29 days
[INFO] The server sends 2 certificates in its chain
[OK] The web vault answers
[OK] The security headers are present
[OK] All 5 services answer: API, Identity, Notifications, Icons, Events
[INFO] Server version 2026.11.0
[OK] The URLs the server advertises match the address you used

No blocking problems found.
```

**The same server, from a machine that doesn't trust the lab's CA:**

```text
[FAIL] The certificate doesn't verify: self-signed certificate in certificate chain.
       It's issued by "Casebook Test Root CA", which this machine doesn't trust. Install
       that CA on each device, or pass --cacert. Node-based tools (the Bitwarden CLI and
       Directory Connector CLI) also need NODE_EXTRA_CA_CERTS.
```

## Tests

```text
pip install pytest
python -m pytest
```

13 offline tests, using no server and no network. They cover:
- the content security policy parser
- Azure connection strings
- certificate names and expiry
- that secret values never appear in a report
- a fake server, used to check the live checks

## Safety

- **The lab is private.** It listens only on `127.0.0.1`, uses the reserved `.test` domain and a private CA, and changed nothing public on its host.
- **No secrets in this repo.**
  - The installation ID and key exist only in the server's own settings. The scripts read them there and never print them.
  - The transcripts were checked for them.
  - Test values are built at runtime, so secret scanners don't mistake them for real keys.

## Licence

MIT, by Aliff.
