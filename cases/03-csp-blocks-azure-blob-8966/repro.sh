#!/usr/bin/env bash
# Case 03: "Send and attachments fail after we moved storage to Azure Blob" (issue #8966).
#
# 1. Shows the content security policy's connect-src as the installer generates it.
# 2. Points Send and attachments at an Azure Blob account, rebuilds and restarts,
#    and checks whether the policy now allows that account's origin.
# 3. Applies the workaround: a custom policy in config.yml, with the origin added.
# 4. Puts the lab's settings back.
# The Azure account is made up, and its key is the word "placeholder": nothing is uploaded.
#
# Run as the bitwarden user on the Bitwarden host.
set -u
LAB="${LAB_DIR:-/opt/bitwarden-casebook}"
BWDATA="$LAB/bwdata"
URL="${BW_URL:-https://vault.casebook.test:18443}"
HOST=$(echo "$URL" | sed -E 's|^https://([^:/]+).*|\1|')
PORT=$(echo "$URL" | sed -E 's|^https://[^:/]+:?([0-9]*).*|\1|'); PORT=${PORT:-443}
ENV="$BWDATA/env/global.override.env"
CONFIG="$BWDATA/config.yml"
ACCOUNT="${AZURE_ACCOUNT:-casebookexample}"
ORIGIN="https://$ACCOUNT.blob.core.windows.net"
CONN="DefaultEndpointsProtocol=https;AccountName=$ACCOUNT;AccountKey=placeholder;EndpointSuffix=core.windows.net"

curl_bw() { curl -s --cacert "$LAB/pki/ca.crt" --resolve "$HOST:$PORT:127.0.0.1" "$@"; }
live_connect_src() {
  curl_bw -I "$URL/" | tr -d '\r' | grep -i '^content-security-policy:' | tr ';' '\n' | grep -i 'connect-src' | sed 's/^ */  /'
}
allows_origin() {
  if live_connect_src | grep -q "$ORIGIN"; then echo "  Allows $ORIGIN: yes"; else echo "  Allows $ORIGIN: no"; fi
}
rebuild_and_restart() {
  # stdin from /dev/null: this script itself may be arriving on stdin.
  (cd "$LAB" && ./bitwarden.sh rebuild </dev/null >/dev/null 2>&1 && ./bitwarden.sh restart </dev/null >/dev/null 2>&1)
  for _ in $(seq 1 40); do
    [ "$(docker inspect --format '{{.State.Health.Status}}' bitwarden-nginx 2>/dev/null)" = healthy ] &&
      [ "$(docker inspect --format '{{.State.Health.Status}}' bitwarden-api 2>/dev/null)" = healthy ] && break
    sleep 5
  done
  echo "  Rebuilt and restarted."
}
bwcheck_lines() {
  python3 "$LAB/tools/bwcheck.py" "$URL" --resolve 127.0.0.1 --cacert "$LAB/pki/ca.crt" --bwdata "$BWDATA" \
    | grep -E "Azure Blob storage at|content security policy (allows|blocks)|No blocking|Problems found" | sed 's/^/  bwcheck: /'
}
set_custom_csp() {
  # $1 is the policy, or empty to go back to the generated one. Python keeps the YAML quoting right.
  python3 - "$CONFIG" "$1" <<'PY'
import re, sys
path, policy = sys.argv[1], sys.argv[2]
text = open(path, encoding="utf-8").read()
value = '"' + policy + '"' if policy else ""
text = re.sub(r"^nginx_header_content_security_policy:.*$", "nginx_header_content_security_policy: " + value, text, flags=re.M)
open(path, "w", encoding="utf-8").write(text)
PY
}

echo "=== 1. connect-src as generated"
live_connect_src

echo
echo "=== 2. Send and attachments pointed at Azure Blob storage"
sed -i '/^globalSettings__\(attachment\|send\)__connectionString=/d' "$ENV"
printf 'globalSettings__attachment__connectionString=%s\nglobalSettings__send__connectionString=%s\n' "$CONN" "$CONN" >> "$ENV"
grep -E '^globalSettings__(attachment|send)__connectionString=' "$ENV" | sed 's/^/  /'
rebuild_and_restart
live_connect_src
allows_origin
bwcheck_lines

echo
echo "=== 3. The workaround: a custom policy in config.yml"
generated=$(grep -oE 'add_header Content-Security-Policy "[^"]+"' "$BWDATA/nginx/default.conf" | head -1 \
  | sed -E 's/^add_header Content-Security-Policy "(.*)"$/\1/')
set_custom_csp "$(echo "$generated" | sed -E "s|connect-src 'self'|connect-src 'self' $ORIGIN|")"
echo "  config.yml now sets nginx_header_content_security_policy (the generated policy, plus the origin in connect-src)"
rebuild_and_restart
live_connect_src
allows_origin
bwcheck_lines

echo
echo "=== 4. Back to the lab's normal settings"
sed -i '/^globalSettings__\(attachment\|send\)__connectionString=/d' "$ENV"
set_custom_csp ""
rebuild_and_restart
allows_origin
