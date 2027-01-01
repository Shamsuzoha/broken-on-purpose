#!/bin/sh
# Creates a self-signed certificate on first boot. It stands in for the
# shop's real certificate, which is why the lab uses "curl -k".
set -eu

dir=/etc/nginx/tls
[ -e "$dir/fullchain.pem" ] && exit 0

mkdir -p "$dir"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes \
    -keyout "$dir/privkey.pem" -out "$dir/fullchain.pem" -days 365 \
    -subj "/CN=shop.lab.test" \
    -addext "subjectAltName=DNS:shop.lab.test,DNS:localhost,IP:127.0.0.1" 2> /dev/null
