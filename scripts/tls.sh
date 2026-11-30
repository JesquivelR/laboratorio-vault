#!/usr/bin/env bash
# Genera el certificado TLS del listener de Vault: una CA de laboratorio y un
# certificado de servidor para localhost, 127.0.0.1 y el nombre vault.lab.local.
# Se puede ejecutar mas de una vez: no regenera lo que ya existe.
# Debe correr antes de "docker compose up -d". Requiere openssl.
set -euo pipefail

cd "$(dirname "$0")/.."

command -v openssl >/dev/null || { echo "Falta openssl en el PATH" >&2; exit 1; }

dir="tls"
mkdir -p "$dir"

if [ ! -f "${dir}/ca.pem" ]; then
  echo "Creando la CA de laboratorio..."
  openssl ecparam -name prime256v1 -genkey -noout -out "${dir}/ca.key"
  openssl req -x509 -new -key "${dir}/ca.key" -sha256 -days 365 \
    -subj "/CN=Laboratorio Vault CA" -out "${dir}/ca.pem"
fi

if [ ! -f "${dir}/vault.pem" ]; then
  echo "Emitiendo el certificado del listener..."
  openssl ecparam -name prime256v1 -genkey -noout -out "${dir}/vault.key"
  openssl req -new -key "${dir}/vault.key" -subj "/CN=vault.lab.local" -out "${dir}/vault.csr"
  openssl x509 -req -in "${dir}/vault.csr" -CA "${dir}/ca.pem" -CAkey "${dir}/ca.key" \
    -CAcreateserial -sha256 -days 90 \
    -extfile <(printf "subjectAltName=DNS:localhost,DNS:vault.lab.local,IP:127.0.0.1\nextendedKeyUsage=serverAuth\n") \
    -out "${dir}/vault.pem"
  rm -f "${dir}/vault.csr"
  # El usuario del contenedor no es el dueno del archivo montado: la llave debe ser
  # legible. Solo es aceptable en un laboratorio con el puerto en 127.0.0.1.
  chmod 644 "${dir}/vault.key"
fi

echo "Listo. Archivos en ${dir}/ (ignorados por git)."
echo "Los clientes usan:"
echo "  export VAULT_ADDR=https://127.0.0.1:8200"
echo "  export VAULT_CACERT=\$PWD/${dir}/ca.pem"
