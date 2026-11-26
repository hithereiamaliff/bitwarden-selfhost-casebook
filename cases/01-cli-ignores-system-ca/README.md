# 01. "We installed our CA, but the Bitwarden CLI still fails"

**Kind:** expected behaviour for Node-based tools, and documented, but easy to miss. Worth a line in the CLI's error message.

## The question

> We use our own certificate authority. We added it to the server's trust store, and `curl` works now, but `bw login` still fails with "self-signed certificate in certificate chain". Is the CLI broken?

## The reply I'd send

> Hi! The CLI isn't broken: it's built on Node.js, and Node uses its own list of trusted CAs, not the system's. So adding your CA with `update-ca-certificates` fixes curl but not the CLI.
>
> Point the CLI at your CA file with an environment variable:
>
> ```bash
> export NODE_EXTRA_CA_CERTS=/path/to/your-ca.crt
> bw login
> ```
>
> The same applies to the Directory Connector CLI. The file should be in PEM format (text starting with `-----BEGIN CERTIFICATE-----`).
>
> While you're there, check the certificate file on the server. Bitwarden's docs ask for the server certificate first, followed by any intermediate CAs, followed by the root CA. If the server sends only its own certificate, every client has to already have the whole chain.

## What the run showed

From [transcript.md](transcript.md): Bitwarden CLI 2026.11.1 on Node 22.23.5, against the lab server.

| Attempt | Result |
|---|---|
| a) No CA anywhere | `self-signed certificate in certificate chain` |
| b) CA added to the system store (`update-ca-certificates`) | `curl` gets HTTP 200, but the CLI fails the same way |
| c) `NODE_EXTRA_CA_CERTS` set | "Invalid master password...": TLS works, and only the made-up login fails |

`bwcheck`, run without the CA, explains the same failure and names `NODE_EXTRA_CA_CERTS` in its hint.

## A note for the team

Bitwarden's [certificate docs](https://bitwarden.com/help/certificates/) already describe `NODE_EXTRA_CA_CERTS`, but the CLI's error doesn't point there. Adding one line to the error would turn this into a self-service fix: "If you use a private CA, set NODE_EXTRA_CA_CERTS". It would show on certificate errors when the server isn't Bitwarden's cloud.

## Run it

On the Bitwarden host, as a user in the docker group:

```bash
bash cases/01-cli-ignores-system-ca/repro.sh
```
