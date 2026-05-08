################################################################################
# GitHub Actions OIDC trust — IAM role assumed by the deploy workflow.
# `sub` claim format documented inline; this is the most-likely-to-fail item
# on Day 2 if not pre-staged. Any auth error from the configure-aws-credentials
# step is almost always a sub-claim mismatch.
################################################################################

# OIDC identity provider. Thumbprints from AWS docs; updated infrequently.
data "tls_certificate" "github" {
  url = "https://token.actions.githubusercontent.com"
}

resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.github.certificates[0].sha1_fingerprint]
}

data "aws_iam_policy_document" "gh_actions_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Restrict to pushes on the main branch from the named repo.
    # Add additional StringLike values for environments or other branches.
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:${var.github_org}/${var.github_repo}:ref:refs/heads/main",
      ]
    }
  }
}

resource "aws_iam_role" "gh_actions_deploy" {
  name               = "${var.project}-gh-actions-deploy"
  assume_role_policy = data.aws_iam_policy_document.gh_actions_trust.json
}

# Permissions: ECR push + EKS describe (kubectl + helm need the cluster endpoint).
data "aws_iam_policy_document" "gh_actions_deploy" {
  statement {
    sid    = "EcrPush"
    effect = "Allow"
    actions = [
      "ecr:GetAuthorizationToken",
      "ecr:BatchCheckLayerAvailability",
      "ecr:GetDownloadUrlForLayer",
      "ecr:GetRepositoryPolicy",
      "ecr:DescribeRepositories",
      "ecr:ListImages",
      "ecr:DescribeImages",
      "ecr:BatchGetImage",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
    ]
    resources = ["*"]
  }

  statement {
    sid       = "EksDescribe"
    effect    = "Allow"
    actions   = ["eks:DescribeCluster", "eks:ListClusters"]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "gh_actions_deploy" {
  name   = "${var.project}-gh-actions-deploy"
  policy = data.aws_iam_policy_document.gh_actions_deploy.json
}

resource "aws_iam_role_policy_attachment" "gh_actions_deploy" {
  role       = aws_iam_role.gh_actions_deploy.name
  policy_arn = aws_iam_policy.gh_actions_deploy.arn
}

# EKS access entry for the deploy role — gives helm/kubectl rights inside the cluster.
resource "aws_eks_access_entry" "gh_actions" {
  cluster_name  = module.eks.cluster_name
  principal_arn = aws_iam_role.gh_actions_deploy.arn
  type          = "STANDARD"
}

resource "aws_eks_access_policy_association" "gh_actions" {
  cluster_name  = module.eks.cluster_name
  principal_arn = aws_iam_role.gh_actions_deploy.arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster"
  }
}
