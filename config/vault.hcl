# Configuracion de Vault para el laboratorio: almacenamiento raft (sin modo dev).
# El listener va sin TLS porque solo se publica en 127.0.0.1; en un entorno
# real se activa TLS y se restringe la red.

ui = true

storage "raft" {
  path    = "/vault/data"
  node_id = "vault-lab-1"
}

listener "tcp" {
  address         = "0.0.0.0:8200"
  cluster_address = "0.0.0.0:8201"
  tls_disable     = true
}

api_addr     = "http://127.0.0.1:8200"
cluster_addr = "http://127.0.0.1:8201"

disable_mlock = false
