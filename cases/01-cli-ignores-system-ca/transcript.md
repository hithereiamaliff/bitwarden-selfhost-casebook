# Transcript: cli ignores system ca

Recorded 2026-11-26 06:26 UTC by running `repro.sh` on the lab server (Debian 12, Docker 29.9), as the `bitwarden` user. Exit code 0. Nothing here was edited by hand, except that secrets would be replaced with [redacted].

```text
node v22.23.5, Bitwarden CLI 2026.11.1

a) No CA anywhere:
FetchError: request to https://vault.casebook.test:18443/identity/accounts/prelogin/password failed, reason: self-signed certificate in certificate chain
b) The CA added to the system trust store with update-ca-certificates:
done.
   curl now gets HTTP 200 from /api/alive
FetchError: request to https://vault.casebook.test:18443/identity/accounts/prelogin/password failed, reason: self-signed certificate in certificate chain
c) NODE_EXTRA_CA_CERTS pointing at the CA:
Invalid master password. Confirm your email is correct and your account was created on vault.casebook.test:18443.
```
