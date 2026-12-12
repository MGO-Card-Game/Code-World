#!/bin/bash
# The emergency route back to the original Web app, including its room server.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
sha256sum -c SHA256SUMS
expected=$(cat image-id)
if docker container inspect code-world >/dev/null 2>&1; then
    test "$(docker inspect --format '{{.Image}}' code-world)" = "$expected"
else
    docker load < web-image.tar.gz
    docker image tag "$expected" code-world:latest
fi
# Normal rollback refuses to interrupt a live Godot game.
if systemctl is-active --quiet dicebound-room@current; then
    cd /opt/dicebound-room
    if [ "${1:-}" != --failed-start ]; then
        state=$(runuser -u nobody -- env HOME=/tmp current/DiceboundServer.x86_64 --headless -- --check --cert=/opt/dicebound-room/public.pem)
        echo "$state" | grep -q '"rooms":0,"players":0' || { echo 'Active Godot rooms. Aborting.'; exit 2; }
    fi
    cd - >/dev/null
fi
systemctl disable --now dicebound-room@current 2>/dev/null || true
if docker container inspect code-world >/dev/null 2>&1; then
    docker start code-world
else
    docker compose -p code-world -f compose.yaml up --no-build -d
fi
curl -fsS --retry 8 --retry-connrefused --max-time 5 http://127.0.0.1:8787/healthz
echo
