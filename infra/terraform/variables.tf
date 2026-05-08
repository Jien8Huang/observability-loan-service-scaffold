variable "project" {
  description = "Project tag applied to all resources."
  type        = string
  default     = "youlend-takehome"
}

variable "aws_region" {
  description = "AWS region. eu-west-2 (London) for the take-home — UK fintech alignment."
  type        = string
  default     = "eu-west-2"
}

variable "cluster_name" {
  description = "EKS cluster name."
  type        = string
  default     = "youlend-takehome"
}

variable "kubernetes_version" {
  description = "Kubernetes version pinned at apply time. Confirm latest stable supported by terraform-aws-modules/eks/aws v20+."
  type        = string
  default     = "1.30"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC."
  type        = string
  default     = "10.42.0.0/16"
}

variable "node_instance_types" {
  description = "Instance types for the managed node group."
  type        = list(string)
  default     = ["t3.medium"]
}

variable "node_group_min_size" {
  type    = number
  default = 2
}

variable "node_group_max_size" {
  type    = number
  default = 4
}

variable "node_group_desired_size" {
  type    = number
  default = 2
}

variable "live_domain" {
  description = "Public DNS name where the SPA is exposed (e.g. youlend-takehome.example.com). Must be a Route53-hosted apex or subdomain."
  type        = string
}

variable "route53_zone_id" {
  description = "Route53 hosted-zone ID that owns live_domain. Looked up if empty."
  type        = string
  default     = ""
}

# ---- Auth0 ----------------------------------------------------------------
# The Auth0 Terraform provider needs a Machine-to-Machine application with the
# Management API authorized. Create the M2M app manually in the Auth0 dashboard
# (one-time step), then export these as TF_VAR_auth0_*.

variable "auth0_domain" {
  description = "Your Auth0 tenant domain, e.g. youlend-takehome.eu.auth0.com."
  type        = string
}

variable "auth0_management_client_id" {
  description = "Client ID of the Auth0 Management M2M application."
  type        = string
  sensitive   = true
}

variable "auth0_management_client_secret" {
  description = "Client secret of the Auth0 Management M2M application."
  type        = string
  sensitive   = true
}

# ---- Datadog --------------------------------------------------------------
# Sign up for the Datadog free trial (datadoghq.eu) on Day 4 to maximise reviewer
# window. Until signup, leave these empty — Datadog provider apply is gated by
# the conditional resource creation in datadog.tf.

variable "datadog_api_key" {
  description = "Datadog API key. Empty until trial is signed up."
  type        = string
  default     = ""
  sensitive   = true
}

variable "datadog_app_key" {
  description = "Datadog APP key. Empty until trial is signed up."
  type        = string
  default     = ""
  sensitive   = true
}

variable "datadog_site" {
  description = "Datadog SaaS site. EU site for eu-west-2 alignment."
  type        = string
  default     = "datadoghq.eu"
}

# ---- GitHub Actions OIDC --------------------------------------------------

variable "github_org" {
  description = "GitHub organisation (or user) that owns the repository."
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name (without org)."
  type        = string
  default     = "youlend-loan-takehome"
}

# ---- Cost guardrails ------------------------------------------------------

variable "monthly_budget_gbp" {
  description = "AWS monthly budget cap for the demo. Alarm fires at 100%."
  type        = number
  default     = 200
}
