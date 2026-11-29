# Vault Proxy del laboratorio: inicia sesion en Vault con un certificado de
# cliente (auto-auth con cert auth) y deja que las aplicaciones locales hablen
# con Vault sin manejar tokens. El certificado lo emite scripts/cert-cliente.sh.

vault {
  address = "https://vault.lab.local:8200"
  ca_cert = "/vault/tls/ca.pem"
}

auto_auth {
  method "cert" {
    mount_path = "auth/cert"
    # reload relee los archivos antes de cada inicio de sesion, asi un
    # certificado renovado se usa sin reiniciar el proxy.
    reload = true
    config = {
      name        = "servidor-web"
      client_cert = "/vault/cliente/cliente.pem"
      client_key  = "/vault/cliente/cliente.key"
    }
  }

  sink "file" {
    config = {
      path = "/vault/proxy/token"
      mode = 0640
    }
  }
}

# Las solicitudes que llegan al proxy sin token usan el token de auto-auth.
api_proxy {
  use_auto_auth_token = true
}

cache {}

# Sin TLS porque el puerto solo se publica en 127.0.0.1 del anfitrion.
listener "tcp" {
  address     = "0.0.0.0:8100"
  tls_disable = true
}
