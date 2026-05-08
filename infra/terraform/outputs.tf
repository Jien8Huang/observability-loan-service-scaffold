output "vpc_id" {
  value = module.vpc.vpc_id
}

output "private_subnets" {
  value = module.vpc.private_subnets
}

output "ecr_repository_urls" {
  description = "ECR repository URLs to push images to. Keys: api, web."
  value       = { for k, repo in aws_ecr_repository.this : k => repo.repository_url }
}

output "ecr_registry" {
  description = "ECR registry URL prefix (account.dkr.ecr.region.amazonaws.com)."
  value       = split("/", aws_ecr_repository.this["api"].repository_url)[0]
}

output "cluster_name" {
  value = module.eks.cluster_name
}

output "cluster_endpoint" {
  value     = module.eks.cluster_endpoint
  sensitive = true
}

output "kubeconfig_command" {
  description = "Run this once after first apply to populate kubectl config."
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}

output "live_url" {
  description = "Public URL once Helm release deploys the Ingress and Route53 alias is added."
  value       = "https://${var.live_domain}/"
}

output "github_actions_role_arn" {
  description = "IAM role ARN to set as the AWS_DEPLOY_ROLE_ARN GitHub secret."
  value       = aws_iam_role.gh_actions_deploy.arn
}
