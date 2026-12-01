# Laboratorio de Vault

Laboratorio local de HashiCorp Vault para practicar una infraestructura de llaves públicas (PKI) con CA raíz e intermedia, autenticación por certificado, Vault Proxy con auto-auth, auditoría, acceso desde GitHub Actions (JWT/OIDC) y Kubernetes, y secretos separados por equipo con políticas como código. Todo corre en Docker Compose, con almacenamiento raft y TLS, sin modo dev y sin recursos en la nube.

## Qué se practica

| Tema | Sección |
| --- | --- |
| CA raíz e intermedia, certificados de corta vida | PKI con CA raíz e intermedia |
| Aplicaciones sin tokens: certificado de cliente y Vault Proxy | Autenticación por certificado, Vault Proxy con auto-auth |
| Trazabilidad de cada solicitud | Audit log |
| CI sin secretos almacenados | Autenticación JWT/OIDC para GitHub Actions |
| Cargas en Kubernetes que leen su secreto | Autenticación Kubernetes con kind |
| Aislamiento entre equipos y control de versiones | KV v2 con control dual, Políticas como código |

## Arquitectura

```mermaid
flowchart LR
    subgraph anfitrion["Anfitrión (127.0.0.1)"]
        cli["CLI de vault y scripts"]
        web["servidor-web (nginx, :8443)"]
    end
    subgraph compose["Docker Compose"]
        vault["vault (raft, TLS, :8200)"]
        proxy["vault-proxy (auto-auth, :8100)"]
        renov["renovador-cert (cada hora)"]
        audit[("vault-logs: audit.log")]
        certs[("certs-web")]
    end
    cli -->|token raíz, TLS| vault
    proxy -->|inicia sesión con certificado de cliente| vault
    renov -->|pide certificado de servidor| proxy
    renov -->|escribe| certs
    web -->|lee| certs
    vault -->|audit device de archivo| audit
    vault --- pki["pki_raiz -> pki_int"]
```

La CA raíz firma solo a la intermedia; la intermedia emite los certificados de servidor (`servidor-web`) y de cliente (`cliente-web`). El proxy se autentica con un certificado de cliente de 1 hora y el renovador usa el token del proxy para pedir cada hora el certificado que sirve nginx.

## Componentes

| Componente | Archivo | Qué hace |
| --- | --- | --- |
| Vault | `docker-compose.yml`, `config/vault.hcl` | Servidor con raft y listener TLS |
| Inicialización | `scripts/init.sh` | Inicializa y des-sella; guarda llaves en `.vault-init/` |
| TLS del listener | `scripts/tls.sh` | CA de laboratorio y certificado para el listener |
| PKI | `scripts/pki.sh` | CA raíz, CA intermedia y rol `servidor-web` |
| Cert auth | `scripts/cert-auth.sh`, `policies/servidor-web.hcl` | Método `cert`, política mínima y rol `cliente-web` |
| Vault Proxy | `proxy/proxy.hcl`, `scripts/cert-cliente.sh` | Auto-auth con certificado de cliente |
| Servidor web | `web/nginx.conf`, `scripts/renovar-cert-web.sh` | nginx con certificado renovado cada hora |
| JWT/OIDC | `scripts/jwt-github.sh`, `policies/github-ci.hcl`, `.github/workflows/leer-secreto.yml` | Rol de GitHub Actions limitado por repositorio y rama |
| Auditoría | `scripts/audit.sh`, `scripts/consultar-audit.sh` | Audit device de archivo y consultas con jq |
| Kubernetes auth | `scripts/k8s-auth.sh`, `k8s/`, `policies/app-k8s.hcl` | Aplicación en kind que lee su secreto con su cuenta de servicio |
| KV v2 por equipo | `scripts/kv-equipos.sh`, `policies/equipo-a.hcl`, `policies/equipo-b.hcl` | Rutas y políticas separadas con check-and-set |
| Políticas como código | `scripts/politicas.sh`, `scripts/probar-politicas.sh` | Carga las políticas y prueba el aislamiento |

## Orden de ejecución

1. `./scripts/tls.sh` y `docker compose up -d`
2. `./scripts/init.sh`
3. `./scripts/pki.sh`
4. `./scripts/cert-auth.sh`
5. `./scripts/audit.sh`
6. `./scripts/cert-cliente.sh` y `docker compose --profile proxy up -d`
7. `./scripts/jwt-github.sh` (opcional, para el workflow de GitHub Actions)
8. `./scripts/k8s-auth.sh` (opcional, requiere kind y kubectl)
9. `./scripts/kv-equipos.sh`
10. `./scripts/politicas.sh` y `./scripts/probar-politicas.sh`

Los pasos 3 a 5 y 7 a 10 usan `VAULT_ADDR`, `VAULT_CACERT` y `VAULT_TOKEN` exportados como en "Arranque local".

Los detalles de cada paso están en las secciones siguientes.

## Costos

El laboratorio no crea recursos en ninguna nube: usa solo contenedores locales, así que el costo es cero. Necesita unos 300 MB de memoria para Vault y los contenedores auxiliares.

## Advertencias de seguridad

Este laboratorio es para aprender, no para producción:

- El token raíz y las llaves de des-sellado quedan en `.vault-init/` en texto plano. En un entorno real se reparten con Shamir entre personas distintas o se usa auto-unseal, y el token raíz se revoca después de la configuración inicial.
- Las contraseñas de `ana` y `beto` son de laboratorio. Cámbialas con `CLAVE_EQUIPO_A` y `CLAVE_EQUIPO_B`, o usa un método de identidad real.
- Todos los puertos se publican solo en `127.0.0.1`. No expongas Vault a internet para probar el workflow de GitHub Actions sin TLS válido y sin restringir el origen.
- La CA raíz vive en el mismo Vault que la intermedia; en producción la raíz se mantiene fuera de línea.
- Los scripts de JWT/OIDC, Kubernetes y KV se escribieron siguiendo la documentación de Vault y se revisaron con `bash -n`, pero requieren Docker, kind o un Vault accesible para ejecutarse de punta a punta.

## Limpieza

```bash
docker compose --profile proxy down -v
rm -rf .vault-init pki-out tls tls-cliente
kind delete cluster --name vault-lab
```

La opción `-v` borra los volúmenes (datos de Vault, audit log y certificados del servidor web). Sin ella, el estado se conserva entre reinicios, pero Vault vuelve sellado y hay que ejecutar de nuevo `./scripts/init.sh`.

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

## Vault Proxy con auto-auth

El Vault Proxy (`proxy/proxy.hcl`) inicia sesión en Vault con un certificado de cliente y reenvía las solicitudes de las aplicaciones locales con el token que obtiene, de modo que la aplicación no guarda ni gestiona tokens.

```bash
./scripts/cert-cliente.sh
docker compose --profile proxy up -d vault-proxy
curl -s http://127.0.0.1:8100/v1/auth/token/lookup-self | jq .data.policies
```

- `scripts/cert-cliente.sh` emite un certificado de 1 hora con el rol `cliente-web` y lo deja en `tls-cliente/` (ignorado por git). Se renueva volviendo a ejecutarlo.
- El método `cert` de auto-auth usa `reload = true`, así que el proxy relee el certificado en cada inicio de sesión sin reiniciarse. El token se renueva solo mientras el certificado siga siendo válido.
- El servicio está en el perfil `proxy` porque necesita Vault inicializado y el certificado ya emitido.
- El proxy habla con Vault por el nombre `vault.lab.local` (alias de red del servicio `vault`), que está en el certificado del listener, y valida la CA de laboratorio.
- Solo el puerto 8100 del anfitrión (127.0.0.1) queda expuesto, sin TLS. En un entorno real el proxy corre junto a la aplicación (sidecar o mismo host) y el listener sigue siendo local.

## Servidor web con certificado renovado

Con el proxy en marcha, el perfil `proxy` levanta también `renovador-cert` y `servidor-web`. El renovador (`scripts/renovar-cert-web.sh`) pide a través del proxy un certificado con el rol `servidor-web` cada hora y lo deja en un volumen compartido; nginx lo sirve en el puerto 8443 y se recarga cada hora para tomar el nuevo.

```bash
docker compose --profile proxy up -d
curl --cacert tls/ca.pem --resolve web.lab.local:8443:127.0.0.1 https://web.lab.local:8443/
```

El certificado dura 24 horas y se renueva cada hora, así que un fallo puntual no deja al servidor sin certificado válido. La llave privada queda en un volumen de Docker, no en el repositorio.

## Audit log

Vault no registra nada por defecto: hay que habilitar un audit device. `scripts/audit.sh` activa uno de tipo archivo que escribe una línea JSON por solicitud y por respuesta en `/vault/logs/audit.log` (volumen `vault-logs`, permisos 0600).

```bash
./scripts/audit.sh
./scripts/consultar-audit.sh logins
```

`scripts/consultar-audit.sh` lee el archivo dentro del contenedor y filtra con `jq`:

- `logins`: inicios de sesión, con la ruta, la política y el TTL del token entregado.
- `errores`: solicitudes que terminaron en error.
- `rutas`: cantidad de solicitudes por ruta.
- `ultimas`: las 10 últimas solicitudes.

Los valores sensibles (tokens, certificados, secretos) se guardan con un hash HMAC-SHA256 y no en claro; sirven para comparar, no para recuperar el dato. Si el audit device no puede escribir, Vault rechaza las solicitudes, así que en un entorno real conviene tener más de uno y rotar el archivo con `logrotate` y una señal `SIGHUP`.

## Autenticación JWT/OIDC para GitHub Actions

El script `scripts/jwt-github.sh` permite que un workflow lea un secreto sin guardar ningún token de Vault en GitHub:

- Método `jwt` configurado con el emisor `https://token.actions.githubusercontent.com`.
- Rol `github-ci` que solo acepta tokens cuyo `sub` sea `repo:<dueño>/<repo>:ref:refs/heads/<rama>` (por defecto este repositorio y la rama `main`) y cuya audiencia sea `https://github.com/<dueño>`. Otras ramas, pull requests y repositorios reciben un rechazo.
- Política `github-ci` (`policies/github-ci.hcl`): lectura de `secretos-ci/data/demo`, nada más. El token dura 10 minutos.
- El workflow `.github/workflows/leer-secreto.yml` se lanza a mano, pide su token OIDC (`id-token: write`) y lee el secreto con `hashicorp/vault-action`.

```bash
GITHUB_REPO=<dueño>/laboratorio-vault ./scripts/jwt-github.sh
```

Para que el workflow funcione, GitHub debe poder alcanzar Vault: define la variable de repositorio `VAULT_ADDR` con una URL pública. El Vault local del laboratorio no lo está, así que esta parte se prueba con un túnel temporal o un Vault de prueba, nunca exponiendo el token raíz.

## Autenticación Kubernetes con kind

`scripts/k8s-auth.sh` levanta un clúster kind y hace que una aplicación lea su secreto con el token de su cuenta de servicio, sin credenciales de Vault en los manifiestos:

- Clúster `vault-lab` (`k8s/kind-config.yaml`). El contenedor de Vault se conecta a la red `kind` con el alias `vault.lab.local`, el nombre que incluye su certificado.
- Método `kubernetes` configurado con la dirección interna del nodo de control y su CA. Como Vault corre fuera del clúster, usa el token de cada aplicación para llamar a TokenReview, por eso `k8s/app-demo.yaml` da a la cuenta `app-demo` el rol `system:auth-delegator`.
- Rol `app-demo` limitado a la cuenta de servicio `app-demo` del namespace `demo`, con la política `app-k8s` (`policies/app-k8s.hcl`): lectura de `secretos-k8s/data/app-demo` y nada más. El token dura 10 minutos.
- El Deployment inicia sesión con el token proyectado en `/var/run/secrets/kubernetes.io/serviceaccount/token`, lee el secreto e imprime el campo `usuario`. Corre sin root, con el sistema de archivos de solo lectura y sin capacidades.

```bash
export VAULT_TOKEN=<token raíz del laboratorio>
./scripts/k8s-auth.sh
kubectl -n demo logs deployment/app-demo   # debe imprimir: app-demo
```

Requiere docker, kind, kubectl y el binario vault. Para borrar el clúster: `kind delete cluster --name vault-lab`.

## KV v2 con control dual entre equipos

`scripts/kv-equipos.sh` crea un motor KV v2 llamado `equipos` con una ruta por equipo y una política por cada uno, de modo que ningún equipo puede leer ni cambiar los secretos del otro:

- Rutas `equipos/equipo-a/*` y `equipos/equipo-b/*`, cada una con un secreto de ejemplo `base-datos`.
- Políticas `equipo-a` y `equipo-b` (`policies/equipo-a.hcl` y `policies/equipo-b.hcl`): crear, leer, actualizar, borrar y listar solo bajo su propia ruta.
- Usuarios de laboratorio `ana` (equipo A) y `beto` (equipo B) con el método `userpass`. Las contraseñas por defecto son de laboratorio; se pueden cambiar con `CLAVE_EQUIPO_A` y `CLAVE_EQUIPO_B`.
- El motor conserva cinco versiones por secreto y exige `check-and-set` (`cas_required=true`): quien escribe debe indicar la versión que vio, así dos personas del mismo equipo no se pisan los cambios.

```bash
export VAULT_TOKEN=<token raíz del laboratorio>
./scripts/kv-equipos.sh
vault login -method=userpass username=ana
vault kv get equipos/equipo-a/base-datos    # permitido
vault kv get equipos/equipo-b/base-datos    # permission denied
```

## Políticas como código y pruebas de aislamiento

Las políticas viven en `policies/` y son la única fuente de verdad. `scripts/politicas.sh` formatea y carga cada archivo (el nombre de la política es el del archivo sin `.hcl`) y borra las políticas de Vault que ya no tienen archivo, salvo `root` y `default`. Así, revisar un cambio de permisos es revisar un diff.

`scripts/probar-politicas.sh` comprueba que cada identidad solo ve lo suyo:

- `ana` lee `equipos/equipo-a` y recibe `permission denied` en `equipos/equipo-b`, al leer y al escribir.
- `beto` hace lo inverso y tampoco puede listar la ruta del equipo A.
- Ningún usuario de equipo lee los secretos de CI.
- La política `github-ci` lee `secretos-ci/demo` y nada más; `app-k8s` solo lee `secretos-k8s/app-demo`. Estas dos se comprueban con `vault token capabilities` sobre un token temporal de cinco minutos.

```bash
export VAULT_TOKEN=<token raíz del laboratorio>
./scripts/politicas.sh
./scripts/probar-politicas.sh
```

El script de pruebas imprime `OK` o `FALLO` por comprobación y termina con código 1 si alguna falla, así que se puede usar como paso de CI. Omite las comprobaciones de CI y Kubernetes si esas políticas todavía no existen.
