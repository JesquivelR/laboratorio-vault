# Configuracion de Vault para el laboratorio: almacenamiento raft (sin modo dev).
# El listener usa TLS (certificado de scripts/tls.sh) porque cert auth lee el
# certificado del cliente durante el saludo TLS. La verificacion del cliente es
# opcional: quien no presente certificado puede seguir usando token.

ui = true

storage "raft" {
  path    = "/vault/data"
  node_id = "vault-lab-1"
}

listener "tcp" {
  address         = "0.0.0.0:8200"
  cluster_address = "0.0.0.0:8201"
  tls_disable     = false
  tls_cert_file   = "/vault/tls/vault.pem"
  tls_key_file    = "/vault/tls/vault.key"
  tls_min_version = "tls12"
  tls_require_and_verify_client_cert = false
}

api_addr     = "https://127.0.0.1:8200"
cluster_addr = "https://127.0.0.1:8201"

disable_mlock = false
