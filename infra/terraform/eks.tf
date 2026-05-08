module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.20"

  cluster_name    = var.cluster_name
  cluster_version = var.kubernetes_version

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  # Public endpoint so the candidate's laptop and GHA can reach the API server.
  # Restrict by CIDR for production. The cluster_endpoint_public_access_cidrs default
  # is 0.0.0.0/0 — fine for take-home demo, flagged in HANDOFF.md as a hardening item.
  cluster_endpoint_public_access  = true
  cluster_endpoint_private_access = true

  enable_cluster_creator_admin_permissions = true

  cluster_addons = {
    coredns                = { most_recent = true }
    kube-proxy             = { most_recent = true }
    vpc-cni                = { most_recent = true }
    eks-pod-identity-agent = { most_recent = true }
    aws-ebs-csi-driver     = { most_recent = true }
  }

  eks_managed_node_groups = {
    default = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = var.node_instance_types
      min_size       = var.node_group_min_size
      max_size       = var.node_group_max_size
      desired_size   = var.node_group_desired_size

      labels = {
        workload = "general"
      }
    }
  }

  tags = {
    Component = "eks"
  }
}

# Convenience: cluster identity for IRSA roles in ingress.tf, datadog-agent.tf, etc.
data "aws_caller_identity" "current" {}

data "aws_iam_openid_connect_provider" "eks" {
  url        = module.eks.cluster_oidc_issuer_url
  depends_on = [module.eks]
}
