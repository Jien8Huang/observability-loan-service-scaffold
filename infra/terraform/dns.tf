data "aws_route53_zone" "live" {
  count        = var.route53_zone_id == "" ? 1 : 0
  name         = join(".", slice(split(".", var.live_domain), 1, length(split(".", var.live_domain))))
  private_zone = false
}

locals {
  route53_zone_id = var.route53_zone_id != "" ? var.route53_zone_id : data.aws_route53_zone.live[0].zone_id
}

# ---- Second-pass apply ---------------------------------------------------
# After the first `terraform apply` brings up the ALB controller and the Helm
# release in U7 deploys the Ingress, the ALB DNS becomes resolvable. Set the
# environment variable TF_VAR_alb_dns_name (or pass via `-var`) to the value of
#   kubectl get ingress youlend-loan -n default \
#     -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
# Then re-apply to create the alias record.

variable "alb_dns_name" {
  description = "ALB DNS name read from the Ingress status after first deploy. Empty until second-pass apply."
  type        = string
  default     = ""
}

variable "alb_zone_id" {
  description = "Hosted zone ID for the ALB (Z*HZ32N86RY6Z* — region-specific). Auto-discovered if alb_dns_name is set."
  type        = string
  default     = ""
}

data "aws_lb" "this" {
  count = var.alb_dns_name != "" ? 1 : 0
  name  = split("-", var.alb_dns_name)[0] # ALB names start with the cluster prefix
}

resource "aws_route53_record" "live" {
  count   = var.alb_dns_name != "" ? 1 : 0
  zone_id = local.route53_zone_id
  name    = var.live_domain
  type    = "A"

  alias {
    name                   = data.aws_lb.this[0].dns_name
    zone_id                = data.aws_lb.this[0].zone_id
    evaluate_target_health = true
  }
}
