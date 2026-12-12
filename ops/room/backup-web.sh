#!/bin/bash
# Keep the original container, plus a tested image archive for independent restore.
set -euo pipefail
umask 077
test "$(docker inspect --format '{{.State.Running}}' code-world)" = true
test "$(docker inspect --format '{{.HostConfig.AutoRemove}}' code-world)" = false
id=$(docker inspect --format '{{.Image}}' code-world)
stamp=$(date -u +%Y%m%dT%H%M%SZ)
backup="/var/backups/dicebound-room/web-$stamp"
install -d -m 700 "$backup"
install -m 700 rollback-web.sh "$backup/rollback-web.sh"
install -m 600 /home/ubuntu/Code-World/compose.yaml "$backup/compose.yaml"
cd "$backup"
printf '%s\n' "$id" > image-id
docker tag "$id" "code-world:rollback-$stamp"
docker image save "code-world:rollback-$stamp" | gzip -1 > web-image.tar.gz
gzip -t web-image.tar.gz
tar -xOf web-image.tar.gz manifest.json | grep -Fq "code-world:rollback-$stamp"
sha256sum image-id compose.yaml web-image.tar.gz rollback-web.sh > SHA256SUMS
sha256sum -c SHA256SUMS
ln -sfnT "$backup" /var/backups/dicebound-room/last-web
printf 'Verified Web rollback %s\n' "$backup"
