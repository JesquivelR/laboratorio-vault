# Politica minima para el servidor web de ejemplo: solo puede pedir
# certificados de servidor con el rol servidor-web y leer la cadena de la CA.
path "pki_int/issue/servidor-web" {
  capabilities = ["update"]
}

path "pki_int/cert/ca_chain" {
  capabilities = ["read"]
}
