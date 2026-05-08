# Local backend is sufficient for a take-home — no shared team state.
# For production work, swap to S3 + DynamoDB locking. Documented in README "Production hardening".
terraform {
  backend "local" {
    path = "terraform.tfstate"
  }
}
