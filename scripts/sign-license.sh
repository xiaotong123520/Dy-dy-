#!/bin/sh
set -eu
# Usage: ./scripts/sign-license.sh private.pem license.json license.txt
KEY="${1:?private key PEM path required}"
PAYLOAD="${2:?license JSON path required}"
OUT="${3:?output license path required}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
openssl dgst -sha256 -sign "$KEY" -out "$TMP/signature.bin" "$PAYLOAD"
base64 < "$PAYLOAD" | tr -d "\r\n" > "$TMP/payload.b64"
base64 < "$TMP/signature.bin" | tr -d "\r\n" > "$TMP/signature.b64"
printf '{"payload":"%s","signature":"%s"}' "$(cat "$TMP/payload.b64")" "$(cat "$TMP/signature.b64")" | base64 | tr -d "\r\n" > "$OUT"
printf "\n" >> "$OUT"
echo "Created offline license: $OUT"
