#!/usr/bin/env bash
# Case 02: "Verification and invitation emails never arrive" on a new self-hosted server.
#
# 1. Shows the mail settings the installer leaves behind, and asks the admin
#    portal to email a login link. Then reads the admin service's log.
# 2. Adds a local test mail server (Mailpit) to Bitwarden's own stack with
#    docker-compose.override.yml, points the mail settings at it, restarts,
#    and asks for the link again. Then reads Mailpit's inbox.
#
# Run as the bitwarden user from anywhere on the Bitwarden host.
set -u
LAB="${LAB_DIR:-/opt/bitwarden-casebook}"
BWDATA="$LAB/bwdata"
URL="${BW_URL:-https://vault.casebook.test:18443}"
HOST=$(echo "$URL" | sed -E 's|^https://([^:/]+).*|\1|')
PORT=$(echo "$URL" | sed -E 's|^https://[^:/]+:?([0-9]*).*|\1|'); PORT=${PORT:-443}
ADMIN="${BW_ADMIN:-admin@casebook.test}"
ENV="$BWDATA/env/global.override.env"
curl_bw() { curl -s --cacert "$LAB/pki/ca.crt" --resolve "$HOST:$PORT:127.0.0.1" "$@"; }

show_mail_settings() {
  grep -E '^globalSettings__mail__(replyToEmail|smtp__(host|port|ssl|username))=' "$ENV" | sed 's/^/  /'
}

request_login_link() {
  local jar token
  jar=$(mktemp)
  token=$(curl_bw -c "$jar" "$URL/admin/login" | grep -oE 'name="__RequestVerificationToken" type="hidden" value="[^"]+"' | head -1 | sed -E 's/.*value="([^"]+)".*/\1/')
  curl_bw -b "$jar" -c "$jar" -o /dev/null -D - \
    --data-urlencode "Email=$ADMIN" --data-urlencode "ReturnUrl=" --data-urlencode "__RequestVerificationToken=$token" \
    "$URL/admin/login" | tr -d '\r' | awk 'tolower($1) ~ /^http/ {code=$2} tolower($1) == "location:" {loc=$2} END {print "  The admin portal answered " code ", redirecting to " loc}'
  rm -f "$jar"
}

errors_logged_since() {
  awk -v since="$1" 'substr($0, 1, 19) >= since && /\[(ERR|WRN|FTL)\]/ && !/SDK key provided is invalid/' \
    "$BWDATA"/logs/admin/Admin/*.txt 2>/dev/null | cut -c1-200
}

restart_bitwarden() {
  # stdin from /dev/null: this script itself may be arriving on stdin.
  (cd "$LAB" && ./bitwarden.sh restart </dev/null >/dev/null 2>&1)
  for _ in $(seq 1 40); do
    [ "$(docker inspect --format '{{.State.Health.Status}}' bitwarden-admin 2>/dev/null)" = healthy ] && break
    sleep 5
  done
  echo "  Restarted. bitwarden-admin is $(docker inspect --format '{{.State.Health.Status}}' bitwarden-admin)."
}

echo "=== 1. As the installer left it"
if ! grep -q '^globalSettings__mail__smtp__host=REPLACE$' "$ENV"; then
  echo "  (Putting the installer's placeholders back first, so the case starts from a fresh install.)"
  sed -i -e 's/^globalSettings__mail__smtp__host=.*/globalSettings__mail__smtp__host=REPLACE/' \
         -e 's/^globalSettings__mail__smtp__port=.*/globalSettings__mail__smtp__port=587/' \
         -e 's/^globalSettings__mail__smtp__username=.*/globalSettings__mail__smtp__username=REPLACE/' \
         -e 's/^globalSettings__mail__smtp__password=.*/globalSettings__mail__smtp__password=REPLACE/' "$ENV"
  rm -f "$BWDATA/docker/docker-compose.override.yml"
  restart_bitwarden
fi
show_mail_settings
since=$(date -u '+%Y-%m-%dT%H:%M:%S')
request_login_link
sleep 5
logged=$(errors_logged_since "$since")
echo "  Errors or warnings the admin service logged since the request: ${logged:-none}"
echo "  (The installer's REPLACE counts as 'not set', so Bitwarden uses a mail service that drops every message.)"

echo
echo "=== 2. With a test mail server in the stack"
cat > "$BWDATA/docker/docker-compose.override.yml" <<'YAML'
# Added for the casebook lab: a local test mail server (Mailpit). Remove for production.
services:
  mailpit:
    image: axllent/mailpit:latest
    container_name: casebook-mailpit
    restart: always
    ports:
      - '127.0.0.1:18025:8025'
    networks:
      - default
      - public
YAML
sed -i -e 's/^globalSettings__mail__smtp__host=.*/globalSettings__mail__smtp__host=mailpit/' \
       -e 's/^globalSettings__mail__smtp__port=.*/globalSettings__mail__smtp__port=1025/' \
       -e 's/^globalSettings__mail__smtp__ssl=.*/globalSettings__mail__smtp__ssl=false/' \
       -e 's/^globalSettings__mail__smtp__username=.*/globalSettings__mail__smtp__username=/' \
       -e 's/^globalSettings__mail__smtp__password=.*/globalSettings__mail__smtp__password=/' "$ENV"
show_mail_settings
restart_bitwarden
request_login_link
sleep 5
echo "  Mailpit's inbox:"
curl -s http://127.0.0.1:18025/api/v1/messages | python3 -c "$(cat <<'PY'
import json, sys
inbox = json.load(sys.stdin)
print("  %d message(s)" % inbox.get("total", 0))
for m in inbox.get("messages", [])[:3]:
    to = ", ".join(a.get("Address", "") for a in m.get("To", []))
    print('  To %s: "%s"' % (to, m.get("Subject")))
PY
)"
