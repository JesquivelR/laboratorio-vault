# Laboratorio de Vault

HashiCorp Vault con PKI, cert auth, Vault Proxy, JWT/OIDC para CI, Kubernetes auth y KV v2.

## Arranque local

Requisitos: Docker con Compose, el binario `vault` y `jq`.

```bash
docker compose up -d
./scripts/init.sh
export VAULT_ADDR=http://127.0.0.1:8200
export VAULT_TOKEN=$(jq -r .root_token .vault-init/init.json)
vault status
```

Vault corre con almacenamiento raft (sin modo dev) y el puerto solo se publica en 127.0.0.1. El script de inicialización guarda las llaves de des-sellado y el token raíz en `.vault-init/`, que está ignorado por git. Es un laboratorio: en un entorno real esas llaves se reparten entre personas distintas o se usa auto-unseal.
