#!/usr/bin/env bash
# Remove the casebook lab: Bitwarden's containers and networks, the test mail
# server, the lab folder (including its database and backups), and the bitwarden
# service account. Run as root on the host. It asks before deleting anything.
#
# Images are kept unless you pass --images. They're listed below so you can
# check nothing else on the host uses them first.
set -euo pipefail
LAB="${LAB_DIR:-/opt/bitwarden-casebook}"
REMOVE_IMAGES="${1:-}"

echo "This removes $LAB (with its database and backups) and the bitwarden user."
read -r -p "Type yes to continue: " answer
[ "$answer" = yes ] || { echo "Nothing removed."; exit 1; }

if [ -x "$LAB/bitwarden.sh" ]; then
  # Stops the stack with docker compose down, which also removes its two networks.
  su -s /bin/bash bitwarden -c "cd '$LAB' && ./bitwarden.sh stop" </dev/null || true
fi
docker ps -a --format '{{.Names}}' | grep -E '^(bitwarden-|casebook-)' | xargs -r docker rm -f

images=$(docker images --format '{{.Repository}}:{{.Tag}}' | grep -E '^(ghcr\.io/bitwarden/|axllent/mailpit:)' || true)
echo "Images the lab used: ${images:-none} (plus node:22, used by case 01)"
if [ "$REMOVE_IMAGES" = "--images" ] && [ -n "$images" ]; then
  docker rmi $images || true
fi

rm -rf "$LAB"
if id bitwarden >/dev/null 2>&1; then deluser --remove-home bitwarden; fi
echo "Lab removed."
