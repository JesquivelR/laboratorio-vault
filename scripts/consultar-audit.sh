#!/usr/bin/env bash
# Consultas de ejemplo sobre el audit log de Vault. Lee el archivo dentro del
# contenedor y filtra con jq. Uso: consultar-audit.sh <consulta>
#   logins    inicios de sesion y metodo de autenticacion
#   errores   solicitudes que terminaron en error
#   rutas     cantidad de solicitudes por ruta
#   ultimas   las 10 ultimas solicitudes
set -euo pipefail

cd "$(dirname "$0")/.."

command -v jq >/dev/null || { echo "Falta jq en el PATH" >&2; exit 1; }

consulta="${1:-ultimas}"
leer() { docker compose exec -T vault cat /vault/logs/audit.log; }

case "$consulta" in
  logins)
    # Cada inicio de sesion exitoso aparece como respuesta con auth.client_token (con hash).
    leer | jq -c 'select(.type == "response" and (.request.path | test("^auth/.+/login")))
      | {hora: .time, ruta: .request.path, metodo: (.auth.metadata.cert_name // .auth.display_name),
         politicas: .auth.policies, ttl: .auth.lease_duration}'
    ;;
  errores)
    leer | jq -c 'select(.error != null and .error != "")
      | {hora: .time, tipo: .type, ruta: .request.path, operacion: .request.operation, error: .error}'
    ;;
  rutas)
    leer | jq -r 'select(.type == "request") | .request.path' | sort | uniq -c | sort -rn
    ;;
  ultimas)
    leer | jq -c 'select(.type == "request")
      | {hora: .time, operacion: .request.operation, ruta: .request.path, ip: .request.remote_address}' | tail -n 10
    ;;
  *)
    echo "Consulta desconocida: $consulta (logins, errores, rutas, ultimas)" >&2
    exit 1
    ;;
esac
