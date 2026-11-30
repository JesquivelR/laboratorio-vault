#!/usr/bin/env bash
# Habilita la autenticacion JWT/OIDC de GitHub Actions en Vault. El workflow
# presenta su token OIDC y recibe un token con la politica github-ci, siempre
# que venga del repositorio y la rama indicados. Se puede ejecutar mas de una vez.
# Requiere VAULT_ADDR y VAULT_TOKEN, y el binario vault.
set -euo pipefail

cd "$(dirname "$0")/.."

export VAULT_ADDR="${VAULT_ADDR:-https://127.0.0.1:8200}"
export VAULT_CACERT="${VAULT_CACERT:-$PWD/tls/ca.pem}"
: "${VAULT_TOKEN:?Define VAULT_TOKEN (token raiz del laboratorio)}"

repo="${GITHUB_REPO:-JesquivelR/laboratorio-vault}"
rama="${GITHUB_RAMA:-main}"

command -v vault >/dev/null || { echo "Falta el binario vault en el PATH" >&2; exit 1; }

echo "== Politica github-ci =="
vault policy write github-ci policies/github-ci.hcl

echo "== Motor KV v2 con un secreto de ejemplo =="
if ! vault secrets list -format=json | grep -q '"secretos-ci/"'; then
  vault secrets enable -path=secretos-ci -version=2 kv
fi
vault kv put secretos-ci/demo usuario=ci-demo clave=valor-de-ejemplo

echo "== Metodo de autenticacion jwt =="
if ! vault auth list -format=json | grep -q '"jwt/"'; then
  vault auth enable jwt
fi
vault write auth/jwt/config \
  oidc_discovery_url="https://token.actions.githubusercontent.com" \
  bound_issuer="https://token.actions.githubusercontent.com"

echo "== Rol limitado por repositorio y rama =="
# El claim sub de GitHub tiene la forma repo:<dueno>/<repo>:ref:refs/heads/<rama>.
# Cualquier otro repositorio, rama o pull request recibe un rechazo.
vault write auth/jwt/role/github-ci \
  role_type=jwt \
  user_claim=sub \
  bound_audiences="https://github.com/${repo%%/*}" \
  bound_subject="repo:${repo}:ref:refs/heads/${rama}" \
  token_policies=github-ci \
  token_ttl=10m token_max_ttl=15m

echo
echo "JWT auth lista para repo:${repo}:ref:refs/heads/${rama}."
echo "Define en el repositorio la variable VAULT_ADDR (una URL alcanzable desde GitHub)"
echo "y ejecuta el workflow Leer secreto de Vault."
