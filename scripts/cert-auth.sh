#!/usr/bin/env bash
# Habilita la autenticacion por certificado en Vault. Un servidor web presenta un
# certificado de cliente emitido por la CA intermedia y recibe un token con la
# politica servidor-web. Se puede ejecutar mas de una vez.
# Requiere VAULT_ADDR y VAULT_TOKEN, haber corrido scripts/pki.sh y el binario vault.
set -euo pipefail

cd "$(dirname "$0")/.."

export VAULT_ADDR="${VAULT_ADDR:-https://127.0.0.1:8200}"
export VAULT_CACERT="${VAULT_CACERT:-$PWD/tls/ca.pem}"
: "${VAULT_TOKEN:?Define VAULT_TOKEN (token raiz del laboratorio)}"

dominio="${PKI_DOMINIO:-lab.local}"
salida="pki-out"

command -v vault >/dev/null || { echo "Falta el binario vault en el PATH" >&2; exit 1; }
vault read -field=certificate pki_int/cert/ca >/dev/null 2>&1 \
  || { echo "Falta la CA intermedia: ejecuta primero scripts/pki.sh" >&2; exit 1; }

mkdir -p "$salida"

echo "== Politica servidor-web =="
vault policy write servidor-web policies/servidor-web.hcl

echo "== Rol de PKI para certificados de cliente =="
# Certificados cortos (1 hora por defecto) para que el proxy los renueve a menudo.
vault write pki_int/roles/cliente-web \
  allowed_domains="${dominio}" \
  allow_subdomains=true \
  allow_bare_domains=false \
  allow_ip_sans=false \
  server_flag=false \
  client_flag=true \
  key_type=ec key_bits=256 \
  max_ttl=24h ttl=1h

echo "== Metodo de autenticacion cert =="
if ! vault auth list -format=json | grep -q '"cert/"'; then
  vault auth enable cert
fi

# Solo se aceptan certificados firmados por la intermedia y con un CN dentro del dominio.
vault read -field=certificate pki_int/cert/ca >"${salida}/ca-intermedia.pem"
vault write auth/cert/certs/servidor-web \
  display_name=servidor-web \
  certificate=@"${salida}/ca-intermedia.pem" \
  allowed_common_names="*.${dominio}" \
  token_policies=servidor-web \
  token_ttl=1h token_max_ttl=4h

echo
echo "Cert auth lista. Para probar un certificado de cliente:"
echo "  vault write pki_int/issue/cliente-web common_name=web.${dominio}"
echo "Inicio de sesion de prueba (el listener ya usa TLS):"
echo "  vault login -method=cert -client-cert=cliente.pem -client-key=cliente.key name=servidor-web"
