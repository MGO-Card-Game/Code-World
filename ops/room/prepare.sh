#!/bin/sh
# Run on the deployment host. Only the public certificate goes to the clients.
set -eu
umask 077
install -d -m 700 /etc/dicebound-room
cd /etc/dicebound-room
if [ ! -e server.key ] && [ ! -e server.pem ]; then
    openssl req -x509 -newkey rsa:3072 -nodes -sha256 -days 1095 \
        -subj '/CN=dicebound-room.invalid' -addext 'subjectAltName=DNS:dicebound-room.invalid' \
        -keyout server.key -out server.pem
fi
test -s server.key
test -s server.pem
chmod 600 server.key
openssl x509 -in server.pem -noout -checkend 86400
openssl x509 -in server.pem -noout -fingerprint -sha256 -enddate
