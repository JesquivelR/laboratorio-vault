# Laboratorio de Vault

HashiCorp Vault con PKI, cert auth, Vault Proxy, JWT/OIDC para CI, Kubernetes auth y KV v2.

## Arranque local

Requisitos: Docker con Compose, el binario `vault`, `jq` y `openssl`.

```bash
./scripts/tls.sh
docker compose up -d
./scripts/init.sh
export VAULT_ADDR=https://127.0.0.1:8200
export VAULT_CACERT=$PWD/tls/ca.pem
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

## Autenticación por certificado

El script `scripts/cert-auth.sh` (después de `pki.sh`) prepara el lado del servidor para que una aplicación entre a Vault con un certificado en lugar de un token:

- Política `servidor-web` (`policies/servidor-web.hcl`): solo puede pedir certificados con el rol `servidor-web` y leer la cadena de la CA.
- Rol `cliente-web` en `pki_int`: certificados de cliente con vigencia de 1 hora (máximo 24), pensados para renovarse a menudo.
- Método `cert` con el rol `servidor-web`: acepta únicamente certificados firmados por la intermedia y con un nombre común dentro de `lab.local`. El token que entrega dura 1 hora.

```bash
./scripts/cert-auth.sh
vault write pki_int/issue/cliente-web common_name=web.lab.local
```

## Listener con TLS

El inicio de sesión con certificado exige TLS en el listener, porque Vault lee el certificado del cliente durante el saludo TLS. Por eso `scripts/tls.sh` crea (una sola vez) una CA de laboratorio y un certificado para `localhost`, `127.0.0.1` y `vault.lab.local` en `tls/`, que está ignorado por git, y `config/vault.hcl` los usa con TLS 1.2 como mínimo.

- La verificación del certificado del cliente es opcional (`tls_require_and_verify_client_cert = false`): quien no presenta certificado sigue entrando con token, y quien lo presenta se valida contra la CA registrada en cert auth.
- Los scripts y el `healthcheck` usan `VAULT_CACERT` para confiar en la CA de laboratorio. No se desactiva la verificación del certificado en ningún sitio.
- La llave del listener queda legible (`644`) para que el usuario del contenedor pueda leerla. Es aceptable aquí porque el puerto solo se publica en 127.0.0.1; en un entorno real la llave pertenece al usuario de Vault y el certificado lo emite una CA propia.

Con el listener en TLS, el paso que sigue es el Vault Proxy con auto-auth.
