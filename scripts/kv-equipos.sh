#!/usr/bin/env bash
# Crea un motor KV v2 compartido con dos rutas separadas, una por equipo, y una
# politica por equipo. Cada equipo tiene su usuario (userpass) y solo opera sobre
# su ruta: el control es dual porque ninguno puede leer ni escribir en la del otro.
# Requiere VAULT_ADDR y VAULT_TOKEN, y el binario vault. Se puede ejecutar mas de una vez.
set -euo pipefail

cd "$(dirname "$0")/.."

export VAULT_ADDR="${VAULT_ADDR:-https://127.0.0.1:8200}"
export VAULT_CACERT="${VAULT_CACERT:-$PWD/tls/ca.pem}"
: "${VAULT_TOKEN:?Define VAULT_TOKEN (token raiz del laboratorio)}"

command -v vault >/dev/null || { echo "Falta el binario vault en el PATH" >&2; exit 1; }

echo "== Motor KV v2 equipos =="
if ! vault secrets list -format=json | grep -q '"equipos/"'; then
  vault secrets enable -path=equipos -version=2 kv
fi
# Conserva cinco versiones y exige indicar la version al escribir (check-and-set),
# para que dos personas del mismo equipo no se pisen los cambios.
vault write equipos/config max_versions=5 cas_required=true

echo "== Politicas por equipo =="
vault policy write equipo-a policies/equipo-a.hcl
vault policy write equipo-b policies/equipo-b.hcl

echo "== Secretos de ejemplo =="
# cas=0 solo crea el secreto si todavia no existe, asi el script es repetible.
vault kv put -cas=0 equipos/equipo-a/base-datos usuario=app-a clave=valor-de-ejemplo-a 2>/dev/null || true
vault kv put -cas=0 equipos/equipo-b/base-datos usuario=app-b clave=valor-de-ejemplo-b 2>/dev/null || true

echo "== Usuarios de cada equipo =="
if ! vault auth list -format=json | grep -q '"userpass/"'; then
  vault auth enable userpass
fi
# Contrasenas de laboratorio: cambialas o usa otro metodo fuera de este ejercicio.
vault write auth/userpass/users/ana password="${CLAVE_EQUIPO_A:-laboratorio-a}" token_policies=equipo-a token_ttl=1h
vault write auth/userpass/users/beto password="${CLAVE_EQUIPO_B:-laboratorio-b}" token_policies=equipo-b token_ttl=1h

echo
echo "Listo. ana (equipo-a) y beto (equipo-b) solo ven su propia ruta en el motor equipos."
