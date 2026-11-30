#!/bin/sh
# Pide al Vault Proxy un certificado de servidor con el rol servidor-web y lo
# renueva cada INTERVALO segundos. El proxy agrega el token de auto-auth, asi
# que este script no maneja credenciales.
set -eu

PROXY="${PROXY_ADDR:-http://vault-proxy:8100}"
DOMINIO="${DOMINIO:-lab.local}"
DESTINO="${DESTINO:-/certs}"
INTERVALO="${INTERVALO:-3600}"

emitir() {
  respuesta=$(wget -qO- --header 'Content-Type: application/json' \
    --post-data "{\"common_name\":\"web.${DOMINIO}\",\"ttl\":\"24h\"}" \
    "${PROXY}/v1/pki_int/issue/servidor-web")
  echo "$respuesta" | jq -r '.data.certificate, .data.ca_chain[]?' >"${DESTINO}/web.pem.tmp"
  echo "$respuesta" | jq -r '.data.private_key' >"${DESTINO}/web.key.tmp"
  chmod 644 "${DESTINO}/web.pem.tmp" "${DESTINO}/web.key.tmp"
  mv "${DESTINO}/web.pem.tmp" "${DESTINO}/web.pem"
  mv "${DESTINO}/web.key.tmp" "${DESTINO}/web.key"
  echo "certificado renovado: $(date -Is)"
}

while true; do
  emitir || echo "fallo al emitir el certificado, se reintenta" >&2
  sleep "$INTERVALO"
done
