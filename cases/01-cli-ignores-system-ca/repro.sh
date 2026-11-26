#!/usr/bin/env bash
# Case 01: "We installed our CA on the server, but the Bitwarden CLI still says
# 'self-signed certificate in certificate chain'."
#
# Runs the official Bitwarden CLI in a throwaway Node container against this
# server three ways: with no CA, with the CA in the system trust store, and with
# NODE_EXTRA_CA_CERTS. The login uses a made-up account, so the error message
# shows how far each attempt gets: a TLS failure, or a rejected password.
#
# Run as a user in the docker group, on the Bitwarden host.
set -u
LAB="${LAB_DIR:-/opt/bitwarden-casebook}"
URL="${BW_URL:-https://vault.casebook.test:18443}"
HOST=$(echo "$URL" | sed -E 's|^https://([^:/]+).*|\1|')

docker run --rm -i --network host --add-host "$HOST:127.0.0.1" -e "URL=$URL" \
  -v "$LAB/pki/ca.crt:/ca/test-ca.crt:ro" node:22 sh -s <<'EOF' 2>&1 | grep -vE '^(npm notice|Could not find)'
npm install -g @bitwarden/cli >/dev/null 2>&1
echo "node $(node --version), Bitwarden CLI $(bw --version)"
bw config server "$URL" >/dev/null

echo
echo "a) No CA anywhere:"
bw login nobody@casebook.test not-the-password 2>&1 | tail -n 1

echo
echo "b) The CA added to the system trust store with update-ca-certificates:"
cp /ca/test-ca.crt /usr/local/share/ca-certificates/test-ca.crt
update-ca-certificates 2>&1 | tail -n 1
echo "   curl now gets HTTP $(curl -s -o /dev/null -w '%{http_code}' "$URL/api/alive") from /api/alive"
bw login nobody@casebook.test not-the-password 2>&1 | tail -n 1

echo
echo "c) NODE_EXTRA_CA_CERTS pointing at the CA:"
NODE_EXTRA_CA_CERTS=/ca/test-ca.crt bw login nobody@casebook.test not-the-password 2>&1 | tail -n 1
EOF
