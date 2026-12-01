# Politica del equipo A: administra sus secretos y no ve los del equipo B.
path "equipos/data/equipo-a/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}

path "equipos/metadata/equipo-a/*" {
  capabilities = ["read", "list", "delete"]
}

# Permite al equipo A explorar la raiz de su propia ruta en la interfaz.
path "equipos/metadata/equipo-a" {
  capabilities = ["list"]
}
