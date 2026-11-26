# Transcript: lite logs stop 8965

Recorded 2026-11-26 06:23 UTC by running `repro.sh` on a Debian 12 server with Docker 29.9, as the `bitwarden` user. Exit code 0. Nothing here was edited by hand, except that secrets would be replaced with [redacted].

```text
ghcr.io/bitwarden/lite@sha256:f2d693cc9ebf73f22c969dae3c36b3747b06edbd1fe2fca7291e5b61e309b960
ghcr.io/bitwarden/lite@sha256:89c1844364fa6fe09e145e73b035c0e01d6194d317fb10853e30bc672a4648fb
Logging variables both images set themselves:
  2026.10.1: globalSettings__logDirectoryByProject=false globalSettings__logRollBySizeLimit=1073741824 
  2026.11.0: globalSettings__logDirectoryByProject=false globalSettings__logRollBySizeLimit=1073741824 
Started all five. Waiting 120s...

=== Run prev: 2026.10.1, minimum settings
On the data volume (/etc/bitwarden/logs): admin-20261126.log api-20261126.log icons-20261126.log identity-20261126.log notifications-20261126.log 
Inside the container only (/var/log/bitwarden): 8 .log files
Start-up crash: none

=== Run a: 2026.11.0, minimum settings
On the data volume (/etc/bitwarden/logs): (no files) 
Inside the container only (/var/log/bitwarden): 8 .log files
Start-up crash: none

=== Run b: 2026.11.0 + GLOBALSETTINGS__BASESERVICEURI__VAULT (capitals)
On the data volume (/etc/bitwarden/logs): (no files) 
Inside the container only (/var/log/bitwarden): 8 .log files
Start-up crash: Item has already been added. Key in dictionary: 'globalsettings__baseserviceuri__vault'

=== Run c: 2026.11.0 + GLOBALSETTINGS__LOGROLLBYSIZELIMIT (capitals)
On the data volume (/etc/bitwarden/logs): (no files) 
Inside the container only (/var/log/bitwarden): 8 .log files
Start-up crash: Item has already been added. Key in dictionary: 'globalsettings__logrollbysizelimit'

=== Run d: 2026.11.0 + globalSettings__baseServiceUri__vault (Lite's spelling)
On the data volume (/etc/bitwarden/logs): (no files) 
Inside the container only (/var/log/bitwarden): 8 .log files
Start-up crash: none

Cleaning up: removing the five containers, their volumes and the env files.
```
