#!/bin/bash
# Run as root, after the staging smoke test and client package check.
set -euo pipefail
cd /opt/dicebound-room
exec 9>/run/dicebound-room-deploy.lock
flock -n 9
release=$(readlink -f candidate)
test -x "$release/DiceboundServer.x86_64"
test "$(basename "$release")" = "${1:?supply staged archive SHA256}"
unit=dicebound-room@current
backup=/var/backups/dicebound-room/last-web
probe() {
    runuser -u nobody -- env HOME=/tmp "$1/DiceboundServer.x86_64" --headless -- \
        --check --port="$2" --cert=/opt/dicebound-room/public.pem
}
require_empty() {
    local status="$1"
    echo "$status"
    grep -q '"rooms":0,"players":0' <<< "$status" || { echo 'Godot rooms still occupied.'; exit 2; }
}
require_idle_web() {
    local status namespace connections host_count
    status=$(curl -fsS --max-time 5 http://127.0.0.1:8787/healthz)
    namespace=$(docker inspect -f '{{.State.Pid}}' code-world)
    connections=$(nsenter -t "$namespace" -n ss -Htn state established '( sport = :8787 )' | wc -l)
    host_count=$(ss -Htn state established '( sport = :8787 )' | wc -l)
    echo "Web $status, client connections $connections, host connections $host_count"
    test "$status" = '{"ok":true,"rooms":0}' && test "$connections" = 0 && test "$host_count" = 0 || {
        echo 'Active Web rooms or connections. No change made.'
        exit 2
    }
}
if systemctl is-active --quiet "$unit" && [ "$(readlink -f current)" = "$release" ]; then
    probe current 8787
    echo "Already active: $release"
    systemctl stop dicebound-room@candidate
    exit 0
fi
systemctl is-active --quiet dicebound-room@candidate
require_empty "$(probe candidate 18787)"
previous=web
if systemctl is-active --quiet "$unit"; then
    previous=$(readlink -f current)
    test -x "$previous/DiceboundServer.x86_64"
    require_empty "$(probe current 8787)"
    sleep 3
    require_empty "$(probe current 8787)"
else
    (cd "$backup" && sha256sum -c SHA256SUMS)
    test "$(docker inspect -f '{{.Image}}' code-world)" = "$(cat "$backup/image-id")"
    require_idle_web
    sleep 3
    require_idle_web
fi
restore_previous() {
    echo 'New service did not become ready, restoring previous release.' >&2
    if [ "$previous" = web ]; then
        "$backup/rollback-web.sh" --failed-start
    else
        ln -sfnT "$previous" current
        systemctl restart "$unit"
    fi
}
printf '%s\n' "$previous" > previous-release
trap restore_previous ERR
if [ "$previous" = web ]; then
    docker stop -t 10 code-world
else
    systemctl stop "$unit"
fi
ln -sfnT "$release" current
systemctl enable --now "$unit"
sleep 1
systemctl is-active --quiet "$unit"
probe current 8787
trap - ERR
echo "Active: $release"
systemctl stop dicebound-room@candidate
