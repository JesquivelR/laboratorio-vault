#!/usr/bin/env bash
# Prueba que cada identidad solo ve lo suyo. Inicia sesion como ana (equipo A) y
# beto (equipo B) y comprueba que leen su ruta y reciben permission denied en la
# ajena; despues comprueba las politicas de CI y de Kubernetes con
# `vault token capabilities` sobre un token temporal. Termina con codigo distinto
# de cero si alguna comprobacion falla.
# Requiere haber ejecutado kv-equipos.sh, jwt-github.sh y k8s-auth.sh (o al menos
# kv-equipos.sh: las comprobaciones de CI y Kubernetes se omiten si faltan sus politicas).
set -uo pipefail

cd "$(dirname "$0")/.."

export VAULT_ADDR="${VAULT_ADDR:-https://127.0.0.1:8200}"
export VAULT_CACERT="${VAULT_CACERT:-$PWD/tls/ca.pem}"
: "${VAULT_TOKEN:?Define VAULT_TOKEN (token raiz del laboratorio)}"
RAIZ="$VAULT_TOKEN"

command -v vault >/dev/null || { echo "Falta el binario vault en el PATH" >&2; exit 1; }

fallos=0

# comprobar <descripcion> <esperado: permitido|denegado> <comando...>
comprobar() {
  local descripcion="$1" esperado="$2"
  shift 2
  if "$@" >/dev/null 2>&1; then resultado=permitido; else resultado=denegado; fi
  if [ "$resultado" = "$esperado" ]; then
    echo "OK    $descripcion ($resultado)"
  else
    echo "FALLO $descripcion: esperado $esperado, obtenido $resultado"
    fallos=$((fallos + 1))
  fi
}

# capacidad <token> <ruta> <capacidad>: exito si el token tiene esa capacidad en la ruta.
capacidad() {
  VAULT_TOKEN="$1" vault token capabilities "$2" | tr ',' '\n' | tr -d ' ' | grep -qx "$3"
}

token_de() {
  VAULT_TOKEN="$RAIZ" vault token create -policy="$1" -ttl=5m -field=token
}

echo "== Equipos: ana y beto =="
token_ana="$(vault login -method=userpass -token-only username=ana password="${CLAVE_EQUIPO_A:-laboratorio-a}")"
token_beto="$(vault login -method=userpass -token-only username=beto password="${CLAVE_EQUIPO_B:-laboratorio-b}")"

comprobar "ana lee equipos/equipo-a/base-datos" permitido env VAULT_TOKEN="$token_ana" vault kv get equipos/equipo-a/base-datos
comprobar "ana lee equipos/equipo-b/base-datos" denegado env VAULT_TOKEN="$token_ana" vault kv get equipos/equipo-b/base-datos
comprobar "ana escribe en equipos/equipo-b/otro" denegado env VAULT_TOKEN="$token_ana" vault kv put -cas=0 equipos/equipo-b/otro clave=x
comprobar "beto lee equipos/equipo-b/base-datos" permitido env VAULT_TOKEN="$token_beto" vault kv get equipos/equipo-b/base-datos
comprobar "beto lee equipos/equipo-a/base-datos" denegado env VAULT_TOKEN="$token_beto" vault kv get equipos/equipo-a/base-datos
comprobar "beto lista equipos/equipo-a" denegado env VAULT_TOKEN="$token_beto" vault kv list equipos/equipo-a
comprobar "ana lee los secretos de CI" denegado env VAULT_TOKEN="$token_ana" vault kv get secretos-ci/demo

echo "== CI de GitHub Actions =="
if vault policy read github-ci >/dev/null 2>&1; then
  token_ci="$(token_de github-ci)"
  comprobar "github-ci lee secretos-ci/data/demo" permitido capacidad "$token_ci" secretos-ci/data/demo read
  comprobar "github-ci escribe secretos-ci/data/demo" denegado capacidad "$token_ci" secretos-ci/data/demo update
  comprobar "github-ci lee equipos/data/equipo-a/base-datos" denegado capacidad "$token_ci" equipos/data/equipo-a/base-datos read
else
  echo "OMITIDO la politica github-ci no existe (ejecuta jwt-github.sh)"
fi

echo "== Aplicacion en Kubernetes =="
if vault policy read app-k8s >/dev/null 2>&1; then
  token_app="$(token_de app-k8s)"
  comprobar "app-k8s lee secretos-k8s/data/app-demo" permitido capacidad "$token_app" secretos-k8s/data/app-demo read
  comprobar "app-k8s escribe secretos-k8s/data/app-demo" denegado capacidad "$token_app" secretos-k8s/data/app-demo update
  comprobar "app-k8s lee secretos-ci/data/demo" denegado capacidad "$token_app" secretos-ci/data/demo read
else
  echo "OMITIDO la politica app-k8s no existe (ejecuta k8s-auth.sh)"
fi

echo
if [ "$fallos" -eq 0 ]; then
  echo "Todas las comprobaciones pasaron."
else
  echo "$fallos comprobaciones fallaron." >&2
  exit 1
fi
