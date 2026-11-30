#!/usr/bin/env bash
# Configura una PKI de dos niveles en Vault: CA raiz, CA intermedia firmada por la raiz
# y un rol para emitir certificados de servidor. Se puede ejecutar mas de una vez.
# Requiere VAULT_ADDR y VAULT_TOKEN (ver README) y los binarios vault y jq.
set -euo pipefail

cd "$(dirname "$0")/.."

export VAULT_ADDR="${VAULT_ADDR:-https://127.0.0.1:8200}"
export VAULT_CACERT="${VAULT_CACERT:-$PWD/tls/ca.pem}"
: "${VAULT_TOKEN:?Define VAULT_TOKEN (token raiz del laboratorio)}"

dominio="${PKI_DOMINIO:-lab.local}"
direccion="${VAULT_ADDR}"
salida="pki-out"

command -v vault >/dev/null || { echo "Falta el binario vault en el PATH" >&2; exit 1; }
command -v jq >/dev/null || { echo "Falta jq en el PATH" >&2; exit 1; }

mkdir -p "$salida"

montar() {
  # montar <ruta> <ttl maximo>: habilita el motor solo si no existe
  if ! vault secrets list -format=json | jq -e --arg r "$1/" 'has($r)' >/dev/null; then
    vault secrets enable -path="$1" pki
  fi
  vault secrets tune -max-lease-ttl="$2" "$1"
}

echo "== CA raiz (pki_raiz, 10 anios) =="
montar pki_raiz 87600h
if ! vault read -field=certificate pki_raiz/cert/ca >/dev/null 2>&1; then
  vault write -field=certificate pki_raiz/root/generate/internal \
    common_name="Laboratorio Vault CA raiz" \
    issuer_name="raiz" \
    ttl=87600h key_type=ec key_bits=256 >"${salida}/ca-raiz.pem"
else
  vault read -field=certificate pki_raiz/cert/ca >"${salida}/ca-raiz.pem"
fi
vault write pki_raiz/config/urls \
  issuing_certificates="${direccion}/v1/pki_raiz/ca" \
  crl_distribution_points="${direccion}/v1/pki_raiz/crl"

echo "== CA intermedia (pki_int, 5 anios) =="
montar pki_int 43800h
if ! vault read -field=certificate pki_int/cert/ca >/dev/null 2>&1; then
  vault write -field=csr pki_int/intermediate/generate/internal \
    common_name="Laboratorio Vault CA intermedia" \
    issuer_name="intermedia" \
    key_type=ec key_bits=256 >"${salida}/intermedia.csr"

  vault write -field=certificate pki_raiz/root/sign-intermediate \
    csr=@"${salida}/intermedia.csr" \
    format=pem_bundle ttl=43800h >"${salida}/intermedia.pem"

  vault write pki_int/intermediate/set-signed certificate=@"${salida}/intermedia.pem"
fi
vault write pki_int/config/urls \
  issuing_certificates="${direccion}/v1/pki_int/ca" \
  crl_distribution_points="${direccion}/v1/pki_int/crl"

echo "== Rol para certificados de servidor =="
# Solo subdominios del dominio del laboratorio, vigencia corta (72 horas).
vault write pki_int/roles/servidor-web \
  allowed_domains="${dominio}" \
  allow_subdomains=true \
  allow_bare_domains=false \
  allow_ip_sans=false \
  server_flag=true \
  client_flag=false \
  key_type=ec key_bits=256 \
  max_ttl=72h ttl=24h

echo
echo "PKI lista. Para emitir un certificado de prueba:"
echo "  vault write pki_int/issue/servidor-web common_name=web.${dominio} ttl=24h"
