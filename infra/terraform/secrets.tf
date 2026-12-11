# Secret placeholders only: Terraform creates the containers, the values are
# generated and written by ops/seed-secrets.sh (never in git or in tfvars).
locals {
  app_secrets = {
    "db-postgres"    = "PostgreSQL superuser (bootstrap only)"
    "db-admin"       = "PostgreSQL role admin (DDL / migrations)"
    "db-app-rw"      = "PostgreSQL role app_rw (the app)"
    "db-app-ro"      = "PostgreSQL role app_ro (Grafana / reporting / exporter)"
    "app-secret-key" = "campus-app SECRET_KEY"
    "grafana-admin"  = "Grafana admin password"
  }
}

resource "aws_secretsmanager_secret" "app" {
  for_each                = local.app_secrets
  name                    = "${var.prefix}/${each.key}"
  description             = each.value
  recovery_window_in_days = 0 # allows destroy + apply from zero in the same day
}

# The k3s join token is the one secret Terraform generates itself: nodes read it
# at boot with their instance role, so it is not in user data.
resource "random_password" "k3s_token" {
  length  = 48
  special = false
}

resource "aws_secretsmanager_secret" "k3s_token" {
  name                    = "${var.prefix}/k3s-token"
  description             = "k3s cluster join token"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "k3s_token" {
  secret_id     = aws_secretsmanager_secret.k3s_token.id
  secret_string = random_password.k3s_token.result
}
