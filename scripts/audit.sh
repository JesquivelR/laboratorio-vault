#!/usr/bin/env bash
# Habilita el audit device de tipo archivo. Vault escribe una linea JSON por
# cada solicitud y respuesta en /vault/logs/audit.log (volumen vault-logs).
# Se puede ejecutar mas de una vez.
# Requiere VAULT_ADDR y VAULT_TOKEN y el binario vault.
set -euo pipefail

cd "$(dirname "$0")/.."

export VAULT_ADDR="${VAULT_ADDR:-https://127.0.0.1:8200}"
export VAULT_CACERT="${VAULT_CACERT:-$PWD/tls/ca.pem}"
: "${VAULT_TOKEN:?Define VAULT_TOKEN (token raiz del laboratorio)}"

command -v vault >/dev/null || { echo "Falta el binario vault en el PATH" >&2; exit 1; }

echo "== Audit device de archivo =="
if vault audit list -format=json | grep -q '"file/"'; then
  echo "Ya estaba habilitado"
else
  vault audit enable file file_path=/vault/logs/audit.log mode=0600
fi

echo
echo "Los valores sensibles se guardan con hash HMAC-SHA256, no en claro."
echo "Para consultar el registro:"
echo "  ./scripts/consultar-audit.sh logins"
