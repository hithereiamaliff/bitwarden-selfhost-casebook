#!/usr/bin/env bash
# Case 04: "Bitwarden Lite stopped writing logs after 2026.11.0" (issue #8965).
#
# Starts five Bitwarden Lite containers side by side, each with SQLite and
# nothing published beyond 127.0.0.1, then compares what each one logs:
#   prev  2026.10.1, the minimum settings
#   a     2026.11.0, the minimum settings
#   b     2026.11.0 + GLOBALSETTINGS__BASESERVICEURI__VAULT    (capitals, as in the report)
#   c     2026.11.0 + GLOBALSETTINGS__LOGROLLBYSIZELIMIT       (capitals, as in the report)
#   d     2026.11.0 + globalSettings__baseServiceUri__vault    (Lite's own spelling)
# The installation ID and key are copied from this host's standard install into
# files only this user can read, and are never printed.
#
# Run as a user in the docker group. Everything it creates is removed at the end.
set -u
LAB="${LAB_DIR:-/opt/bitwarden-casebook}"
WORK="$LAB/lite-case"
WAIT="${WAIT_SECONDS:-120}"
NEW="ghcr.io/bitwarden/lite:2026.11.0"
OLD="ghcr.io/bitwarden/lite:2026.10.1"

mkdir -p "$WORK" && chmod 700 "$WORK"
env_file="$LAB/bwdata/env/global.override.env"
id=$(grep '^globalSettings__installation__id=' "$env_file" | cut -d= -f2-)
key=$(grep '^globalSettings__installation__key=' "$env_file" | cut -d= -f2-)
base() {
  printf 'BW_DOMAIN=lite.casebook.test\nBW_DB_PROVIDER=sqlite\nBW_DB_FILE=/etc/bitwarden/vault.db\n'
  printf 'BW_INSTALLATION_ID=%s\nBW_INSTALLATION_KEY=%s\n' "$id" "$key"
}
base > "$WORK/prev.env"
base > "$WORK/a.env"
{ base; echo 'GLOBALSETTINGS__BASESERVICEURI__VAULT=http://lite.casebook.test'; } > "$WORK/b.env"
{ base; echo 'GLOBALSETTINGS__LOGROLLBYSIZELIMIT=104857600'; } > "$WORK/c.env"
{ base; echo 'globalSettings__baseServiceUri__vault=http://lite.casebook.test'; } > "$WORK/d.env"
chmod 600 "$WORK"/*.env

for image in "$OLD" "$NEW"; do
  docker pull -q "$image" >/dev/null
  docker image inspect --format "{{index .RepoDigests 0}}" "$image"
done
echo "Logging variables both images set themselves:"
for image in "$OLD" "$NEW"; do
  echo "  ${image##*:}: $(docker image inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "$image" | grep -i '^globalSettings__log' | tr '\n' ' ')"
done

port=19080
for run in prev a b c d; do
  image="$NEW"; [ "$run" = prev ] && image="$OLD"
  docker rm -f "casebook-lite-$run" >/dev/null 2>&1
  docker run -d --name "casebook-lite-$run" --env-file "$WORK/$run.env" -p "127.0.0.1:$port:8080" "$image" >/dev/null
  port=$((port + 1))
done
echo "Started all five. Waiting ${WAIT}s..."
sleep "$WAIT"

describe() {
  case $1 in
    prev) echo "2026.10.1, minimum settings";;
    a) echo "2026.11.0, minimum settings";;
    b) echo "2026.11.0 + GLOBALSETTINGS__BASESERVICEURI__VAULT (capitals)";;
    c) echo "2026.11.0 + GLOBALSETTINGS__LOGROLLBYSIZELIMIT (capitals)";;
    d) echo "2026.11.0 + globalSettings__baseServiceUri__vault (Lite's spelling)";;
  esac
}
for run in prev a b c d; do
  name="casebook-lite-$run"
  echo
  echo "=== Run $run: $(describe "$run")"
  volume_logs=$(docker exec "$name" sh -c 'find /etc/bitwarden/logs -type f 2>/dev/null | sort')
  inside_logs=$(docker exec "$name" sh -c 'find /var/log/bitwarden -maxdepth 1 -type f -name "*.log" 2>/dev/null | wc -l')
  echo "On the data volume (/etc/bitwarden/logs): ${volume_logs:-(no files)}" | sed 's|/etc/bitwarden/logs/||g' | tr '\n' ' '
  echo
  echo "Inside the container only (/var/log/bitwarden): $inside_logs .log files"
  crash=$(docker logs "$name" 2>&1 | grep -oE "Item has already been added. Key in dictionary: '[^']+'" | head -1)
  echo "Start-up crash: ${crash:-none}"
done

echo
echo "Cleaning up: removing the five containers, their volumes and the env files."
for run in prev a b c d; do docker rm -f -v "casebook-lite-$run" >/dev/null 2>&1; done
rm -rf "$WORK"
