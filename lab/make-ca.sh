#!/usr/bin/env bash
# Make a private certificate authority and a server certificate for the lab,
# the way many companies run an internal Bitwarden.
#
# Writes into ./pki: ca.crt and ca.key (the CA), private.key, and certificate.crt,
# which holds the server certificate followed by the CA. Bitwarden's docs ask for
# that order: "The first certificate in the file should be your server certificate,
# followed by any intermediate CA certificate(s), followed by the root CA."
#
#   DOMAIN=vault.example.test DAYS=30 ./make-ca.sh
set -euo pipefail
DOMAIN="${DOMAIN:-vault.casebook.test}"
DAYS="${DAYS:-30}"
mkdir -p pki && cd pki

openssl req -x509 -newkey rsa:4096 -sha256 -days "$DAYS" -nodes -keyout ca.key -out ca.crt \
  -subj "/O=Bitwarden casebook test/CN=Casebook Test Root CA" 2>/dev/null
openssl req -newkey rsa:2048 -nodes -keyout private.key -out server.csr \
  -subj "/O=Bitwarden casebook test/CN=$DOMAIN" 2>/dev/null
printf 'subjectAltName=DNS:%s\nbasicConstraints=CA:FALSE\nkeyUsage=digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\n' \
  "$DOMAIN" > server.ext
openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out server-only.crt \
  -days "$DAYS" -sha256 -extfile server.ext 2>/dev/null
cat server-only.crt ca.crt > certificate.crt
chmod 600 ca.key private.key

openssl x509 -in server-only.crt -noout -subject -issuer -enddate -ext subjectAltName
openssl verify -CAfile ca.crt server-only.crt
echo "certificate.crt holds $(grep -c 'BEGIN CERTIFICATE' certificate.crt) certificates: the server's, then the CA."
echo "Copy certificate.crt, private.key and ca.crt to ./bwdata/ssl/$DOMAIN/ on the Bitwarden host."
