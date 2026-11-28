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

## PKI con CA raíz e intermedia

El script `scripts/pki.sh` monta dos motores PKI y se puede ejecutar varias veces sin duplicar nada:

- `pki_raiz`: CA raíz con curva P-256 y vigencia de 10 años. Solo firma a la intermedia.
- `pki_int`: CA intermedia firmada por la raíz (5 años). Es la que emite certificados.
- Rol `servidor-web` en `pki_int`: solo subdominios de `lab.local` (cambia el dominio con `PKI_DOMINIO`), sin IP en los SAN, certificados de servidor con vigencia de 24 horas por defecto y máximo de 72.

```bash
./scripts/pki.sh
vault write pki_int/issue/servidor-web common_name=web.lab.local ttl=24h
```

El certificado de la CA raíz queda en `pki-out/ca-raiz.pem` (ignorado por git) para instalarlo como confianza en los clientes de prueba. Una CA raíz con la llave dentro de Vault y en el mismo servidor que la intermedia es válida para un laboratorio; en producción la raíz se mantiene fuera de línea y solo se usa para firmar a la intermedia.
