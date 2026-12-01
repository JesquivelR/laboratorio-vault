#!/usr/bin/env bash
# Politicas como codigo: carga en Vault todos los archivos de policies/ y borra las
# politicas que ya no tienen archivo. El nombre de cada politica es el del archivo
# sin la extension. Requiere VAULT_ADDR y VAULT_TOKEN, y el binario vault.
set -euo pipefail

cd "$(dirname "$0")/.."

export VAULT_ADDR="${VAULT_ADDR:-https://127.0.0.1:8200}"
export VAULT_CACERT="${VAULT_CACERT:-$PWD/tls/ca.pem}"
: "${VAULT_TOKEN:?Define VAULT_TOKEN (token raiz del laboratorio)}"

command -v vault >/dev/null || { echo "Falta el binario vault en el PATH" >&2; exit 1; }

echo "== Politicas desde policies/ =="
declaradas=" "
for archivo in policies/*.hcl; do
  nombre="$(basename "$archivo" .hcl)"
  vault policy fmt "$archivo"
  vault policy write "$nombre" "$archivo"
  declaradas+="$nombre "
done

echo "== Politicas sin archivo =="
for nombre in $(vault policy list); do
  case "$nombre" in
    root | default) continue ;;
  esac
  if [[ "$declaradas" != *" $nombre "* ]]; then
    echo "Borrando $nombre, no existe en policies/"
    vault policy delete "$nombre"
  fi
done
