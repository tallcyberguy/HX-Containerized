#!/bin/bash
# HX Containerized entrypoint
#  1. on first start, replace the TLS cert/key shipped in the upstream repo
#     (that key is public) with a unique self-signed pair (SAN from HXTOOL_CERT_SAN)
#  2. start dbus + gnome-keyring, unlocked with a random per-install password
#  3. run hxtool.py (extra container args are passed through, e.g. --clear-sessions)
set -euo pipefail
cd /opt/hxtool

DATA=/opt/hxtool/data
mkdir -p "$DATA/home" "$XDG_DATA_HOME"

if [ ! -f "$DATA/.cert_generated" ]; then
    SAN="${HXTOOL_CERT_SAN:-DNS:localhost,IP:127.0.0.1}"
    CN="${HXTOOL_CERT_CN:-hxtool}"
    echo "[entrypoint] generating TLS certificate (CN=$CN, SAN=$SAN)"
    openssl req -x509 -newkey rsa:3072 -sha256 -days 825 -nodes \
        -keyout "$DATA/hxtool.key" -out "$DATA/hxtool.crt" \
        -subj "/CN=$CN" -addext "subjectAltName=$SAN" 2>/dev/null
    chmod 600 "$DATA/hxtool.key"
    touch "$DATA/.cert_generated"
fi

PASSWORD_FILE="$DATA/.keyring_password"
if [ ! -f "$PASSWORD_FILE" ]; then
    head -c 32 /dev/urandom | base64 | tr -d '\n' > "$PASSWORD_FILE"
    chmod 600 "$PASSWORD_FILE"
fi

exec dbus-run-session -- bash -c '
    gnome-keyring-daemon --unlock --components=secrets < "'"$PASSWORD_FILE"'" > /dev/null
    exec python3 hxtool.py "$@"
' hxtool "$@"
