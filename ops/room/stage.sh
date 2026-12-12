#!/bin/bash
# Invoke with sudo from the uploaded directory, after verifying the archive.
set -euo pipefail
exec 9>/run/dicebound-room-deploy.lock
flock -n 9
base=/opt/dicebound-room
archive=Dicebound-LinuxServer-x64.tar.gz
hash=$(sha256sum "$archive" | cut -d ' ' -f1)
test "$hash" = "${1:?supply expected archive SHA256}"
release="$base/releases/$hash"
test -s /etc/dicebound-room/server.pem
test -s /etc/dicebound-room/server.key
openssl x509 -in /etc/dicebound-room/server.pem -noout -checkend 86400
cmp <(openssl x509 -in room_server.pem -outform DER) <(openssl x509 -in /etc/dicebound-room/server.pem -outform DER) || {
    echo 'The client certificate differs from the server certificate.' >&2
    exit 1
}
install -d -m 755 "$base" "$base/releases"
files=(./DiceboundServer.x86_64 ./DiceboundServer.pck ./Godot-LICENSE.txt ./Godot-COPYRIGHT.txt)
if [ -d "$release" ]; then
    # Re-staging an active build must never overwrite the running executable.
    for file in "${files[@]}"; do
        tar -xOzf "$archive" "$file" | cmp - "$release/$file"
    done
else
    tmp=$(mktemp -d "$base/releases/.unpack-XXXXXXXX")
    tar -xzf "$archive" --no-same-owner -C "$tmp" "${files[@]}"
    chmod 755 "$tmp" "$tmp/DiceboundServer.x86_64"
    chmod 644 "$tmp/DiceboundServer.pck"
    mv -T "$tmp" "$release"
fi
test -x "$release/DiceboundServer.x86_64"
install -m 644 /etc/dicebound-room/server.pem "$base/public.pem"
install -m 644 dicebound-room@.service /etc/systemd/system/dicebound-room@.service
printf 'BIND=127.0.0.1\nPORT=18787\n' > /etc/dicebound-room/candidate.env
printf 'BIND=0.0.0.0\nPORT=8787\n' > /etc/dicebound-room/current.env
systemctl daemon-reload
ln -sfnT "$release" "$base/candidate"
systemctl restart dicebound-room@candidate
cd "$base"
for i in 1 2 3 4 5; do
    sleep 1
    if runuser -u nobody -- env HOME=/tmp "$base/candidate/DiceboundServer.x86_64" --headless -- --check --port=18787 --cert="$base/public.pem"; then
        echo "Staged $hash on loopback port 18787"
        exit 0
    fi
done
journalctl -u dicebound-room@candidate -n 12 --no-pager
exit 1
