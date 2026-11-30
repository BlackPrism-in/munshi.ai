#!/bin/bash
# Usage: bash scripts/add-secret.sh NAME
# Asks for the value without showing it, then saves NAME=value in .env (replacing an existing NAME line).
set -euo pipefail
name="${1:?Usage: bash scripts/add-secret.sh NAME}"
case "$name" in *[!A-Z0-9_]*) echo "NAME must be like GEMINI_API_KEY"; exit 1;; esac
cd "$(dirname "$0")/.."
read -r -s -p "Paste $name (hidden), then press Enter: " value
echo
if [ -z "$value" ]; then echo "Nothing entered; .env unchanged."; exit 1; fi
touch .env
grep -v "^${name}=" .env > .env.tmp || true
printf '%s=%s\n' "$name" "$value" >> .env.tmp
mv .env.tmp .env
chmod 600 .env
unset value
echo "Saved $name to .env"
