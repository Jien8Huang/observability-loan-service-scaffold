################################################################################
# Auth0 SPA application for the YouLend loan service.
#
# The Auth0 Management M2M app is a manual prerequisite (see HANDOFF.md):
# this file ASSUMES TF_VAR_auth0_management_client_id / _secret are already set
# and the M2M app has Management API scopes for clients:create/read/update.
#
# Both callback URLs are registered from day one to avoid the chicken-and-egg
# sequencing where the live URL doesn't exist yet.
################################################################################

resource "auth0_client" "loan_spa" {
  name            = "${var.project}-spa"
  description     = "YouLend Loan SPA — take-home demo"
  app_type        = "spa"
  is_first_party  = true
  oidc_conformant = true

  callbacks = [
    "http://localhost:4200/callback",
    "https://${var.live_domain}/callback",
  ]

  allowed_logout_urls = [
    "http://localhost:4200",
    "https://${var.live_domain}",
  ]

  web_origins = [
    "http://localhost:4200",
    "https://${var.live_domain}",
  ]

  allowed_origins = [
    "http://localhost:4200",
    "https://${var.live_domain}",
  ]

  grant_types = [
    "authorization_code",
    "implicit",
    "refresh_token",
  ]

  jwt_configuration {
    alg                 = "RS256"
    lifetime_in_seconds = 36000
  }
}

output "auth0_client_id" {
  description = "Auth0 SPA client ID — pass into the SPA build via AUTH0_CLIENT_ID env at container start."
  value       = auth0_client.loan_spa.client_id
}

output "auth0_domain" {
  description = "Auth0 tenant domain — pass into the SPA build via AUTH0_DOMAIN env at container start."
  value       = var.auth0_domain
}
