# Politica del equipo B: administra sus secretos y no ve los del equipo A.
path "equipos/data/equipo-b/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}

path "equipos/metadata/equipo-b/*" {
  capabilities = ["read", "list", "delete"]
}

# Permite al equipo B explorar la raiz de su propia ruta en la interfaz.
path "equipos/metadata/equipo-b" {
  capabilities = ["list"]
}
