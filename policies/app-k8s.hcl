# Politica de la aplicacion en Kubernetes: solo lectura de su propio secreto.
path "secretos-k8s/data/app-demo" {
  capabilities = ["read"]
}
