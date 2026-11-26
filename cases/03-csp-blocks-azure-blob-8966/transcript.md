# Transcript: csp blocks azure blob 8966

Recorded 2026-11-26 06:39 UTC by running `repro.sh` on the lab server (Debian 12, Docker 29.9), as the `bitwarden` user. Exit code 0. Nothing here was edited by hand, except that secrets would be replaced with [redacted].

```text
=== 1. connect-src as generated
  connect-src 'self' wss://vault.casebook.test https://api.pwnedpasswords.com https://api.2fa.directory

=== 2. Send and attachments pointed at Azure Blob storage
  globalSettings__attachment__connectionString=DefaultEndpointsProtocol=https;AccountName=casebookexample;AccountKey=placeholder;EndpointSuffix=core.windows.net
  globalSettings__send__connectionString=DefaultEndpointsProtocol=https;AccountName=casebookexample;AccountKey=placeholder;EndpointSuffix=core.windows.net
  Rebuilt and restarted.
  connect-src 'self' wss://vault.casebook.test https://api.pwnedpasswords.com https://api.2fa.directory
  Allows https://casebookexample.blob.core.windows.net: no
  bwcheck: [INFO] Attachments: Azure Blob storage at https://casebookexample.blob.core.windows.net
  bwcheck: [INFO] Send files: Azure Blob storage at https://casebookexample.blob.core.windows.net
  bwcheck: [FAIL] The content security policy blocks https://casebookexample.blob.core.windows.net.
  bwcheck: Problems found: see FAIL lines.

=== 3. The workaround: a custom policy in config.yml
  config.yml now sets nginx_header_content_security_policy (the generated policy, plus the origin in connect-src)
  Rebuilt and restarted.
  connect-src 'self' https://casebookexample.blob.core.windows.net wss://vault.casebook.test https://api.pwnedpasswords.com https://api.2fa.directory
  Allows https://casebookexample.blob.core.windows.net: yes
  bwcheck: [INFO] Attachments: Azure Blob storage at https://casebookexample.blob.core.windows.net
  bwcheck: [INFO] Send files: Azure Blob storage at https://casebookexample.blob.core.windows.net
  bwcheck: [OK] The content security policy allows https://casebookexample.blob.core.windows.net
  bwcheck: No blocking problems found.

=== 4. Back to the lab's normal settings
  Rebuilt and restarted.
  Allows https://casebookexample.blob.core.windows.net: no
```
