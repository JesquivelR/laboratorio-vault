#!/usr/bin/env bash
# Crea un clúster kind, habilita la autenticacion kubernetes en Vault y despliega
# una aplicacion que lee su secreto con el token de su cuenta de servicio.
# Requiere docker, kind, kubectl, el binario vault, VAULT_ADDR y VAULT_TOKEN.
# Se puede ejecutar mas de una vez.
set -euo pipefail

cd "$(dirname "$0")/.."

export VAULT_ADDR="${VAULT_ADDR:-https://127.0.0.1:8200}"
export VAULT_CACERT="${VAULT_CACERT:-$PWD/tls/ca.pem}"
: "${VAULT_TOKEN:?Define VAULT_TOKEN (token raiz del laboratorio)}"

for cmd in docker kind kubectl vault; do
  command -v "$cmd" >/dev/null || { echo "Falta $cmd en el PATH" >&2; exit 1; }
done

nombre="vault-lab"

echo "== Clúster kind =="
if ! kind get clusters | grep -qx "$nombre"; then
  kind create cluster --config k8s/kind-config.yaml
fi
kubectl config use-context "kind-${nombre}" >/dev/null

echo "== Red compartida entre Vault y kind =="
# Los nodos de kind resuelven vault.lab.local a traves de la red docker "kind".
if ! docker inspect vault-lab --format '{{json .NetworkSettings.Networks}}' | grep -q '"kind"'; then
  docker network connect --alias vault.lab.local kind vault-lab
fi

echo "== Aplicacion y cuenta de servicio =="
kubectl apply -f k8s/app-demo.yaml
kubectl -n demo create configmap vault-ca --from-file=ca.pem="$VAULT_CACERT" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "== Politica y secreto de ejemplo =="
vault policy write app-k8s policies/app-k8s.hcl
if ! vault secrets list -format=json | grep -q '"secretos-k8s/"'; then
  vault secrets enable -path=secretos-k8s -version=2 kv
fi
vault kv put secretos-k8s/app-demo usuario=app-demo clave=valor-de-ejemplo

echo "== Metodo de autenticacion kubernetes =="
if ! vault auth list -format=json | grep -q '"kubernetes/"'; then
  vault auth enable kubernetes
fi
# Vault corre fuera del clúster: usa la direccion interna del nodo de control y
# el token de cada aplicacion como credencial para TokenReview.
vault write auth/kubernetes/config \
  kubernetes_host="https://${nombre}-control-plane:6443" \
  kubernetes_ca_cert="$(kubectl config view --raw --minify --flatten \
    -o jsonpath='{.clusters[0].cluster.certificate-authority-data}' | base64 -d)" \
  disable_local_ca_jwt=true

# Solo la cuenta de servicio app-demo del namespace demo puede usar el rol.
vault write auth/kubernetes/role/app-demo \
  bound_service_account_names=app-demo \
  bound_service_account_namespaces=demo \
  audience=https://kubernetes.default.svc.cluster.local \
  token_policies=app-k8s \
  token_ttl=10m token_max_ttl=15m

kubectl -n demo rollout restart deployment/app-demo >/dev/null
kubectl -n demo rollout status deployment/app-demo --timeout=120s
echo
echo "Listo. Revisa el resultado con: kubectl -n demo logs deployment/app-demo"
echo "Debe imprimir: app-demo"
