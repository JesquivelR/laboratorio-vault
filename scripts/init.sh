#!/usr/bin/env bash
# Inicializa y des-sella Vault la primera vez; en las siguientes solo des-sella.
# Las llaves de des-sellado y el token raiz quedan en .vault-init/ (ignorado por git).
set -euo pipefail

cd "$(dirname "$0")/.."

export VAULT_ADDR="${VAULT_ADDR:-https://127.0.0.1:8200}"
export VAULT_CACERT="${VAULT_CACERT:-$PWD/tls/ca.pem}"
estado_dir=".vault-init"
archivo="${estado_dir}/init.json"

command -v vault >/dev/null || { echo "Falta el binario vault en el PATH" >&2; exit 1; }
command -v jq >/dev/null || { echo "Falta jq en el PATH" >&2; exit 1; }

echo "Esperando a que Vault responda en ${VAULT_ADDR}..."
for _ in $(seq 1 30); do
  codigo=0
  vault status >/dev/null 2>&1 || codigo=$?
  # 0 activo, 2 sellado; 1 es error de conexion
  [ "$codigo" -ne 1 ] && break
  sleep 2
done
[ "$codigo" -ne 1 ] || { echo "Vault no responde" >&2; exit 1; }

if vault status -format=json | jq -e '.initialized == false' >/dev/null; then
  echo "Inicializando Vault (5 llaves, umbral 3)..."
  mkdir -p "$estado_dir"
  chmod 700 "$estado_dir"
  umask 077
  vault operator init -key-shares=5 -key-threshold=3 -format=json > "$archivo"
fi

[ -f "$archivo" ] || { echo "Vault ya esta inicializado pero falta ${archivo}" >&2; exit 1; }

if vault status -format=json | jq -e '.sealed == true' >/dev/null; then
  echo "Des-sellando Vault..."
  for i in 0 1 2; do
    vault operator unseal "$(jq -r ".unseal_keys_b64[${i}]" "$archivo")" >/dev/null
  done
fi

vault status
echo
echo "Listo. Para usar el token raiz en esta terminal:"
echo "  export VAULT_ADDR=${VAULT_ADDR}"
echo "  export VAULT_CACERT=${VAULT_CACERT}"
echo "  export VAULT_TOKEN=\$(jq -r .root_token ${archivo})"
