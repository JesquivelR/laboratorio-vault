#!/usr/bin/env bash
# Emite un certificado de cliente de corta vida (rol cliente-web) y lo deja en
# tls-cliente/ para el Vault Proxy. Volver a ejecutarlo lo renueva: el proxy lo
# relee en su siguiente inicio de sesion.
# Requiere VAULT_ADDR y VAULT_TOKEN, haber corrido scripts/cert-auth.sh, vault y jq.
set -euo pipefail

cd "$(dirname "$0")/.."

export VAULT_ADDR="${VAULT_ADDR:-https://127.0.0.1:8200}"
export VAULT_CACERT="${VAULT_CACERT:-$PWD/tls/ca.pem}"
: "${VAULT_TOKEN:?Define VAULT_TOKEN (token raiz del laboratorio)}"

dominio="${PKI_DOMINIO:-lab.local}"
ttl="${CERT_TTL:-1h}"
salida="tls-cliente"

for cmd in vault jq; do
  command -v "$cmd" >/dev/null || { echo "Falta $cmd en el PATH" >&2; exit 1; }
done

mkdir -p "$salida"
respuesta=$(vault write -format=json pki_int/issue/cliente-web \
  common_name="web.${dominio}" ttl="$ttl")

# Se escribe a un archivo temporal y se renombra para que el proxy nunca lea
# un certificado a medias.
umask 077
jq -r '.data.certificate' <<<"$respuesta" >"${salida}/cliente.pem.tmp"
jq -r '.data.private_key' <<<"$respuesta" >"${salida}/cliente.key.tmp"
# El usuario del contenedor del proxy necesita leer la llave montada; el
# directorio no se publica y esta ignorado por git (ver el README).
chmod 644 "${salida}/cliente.pem.tmp" "${salida}/cliente.key.tmp"
mv "${salida}/cliente.pem.tmp" "${salida}/cliente.pem"
mv "${salida}/cliente.key.tmp" "${salida}/cliente.key"

echo "Certificado de cliente emitido en ${salida}/ (vigencia ${ttl}, CN web.${dominio})"
echo "Numero de serie: $(jq -r '.data.serial_number' <<<"$respuesta")"
