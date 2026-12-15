# ---------------------------------------------------------------
# Keyless GitLab CI -> ECR (AWS side of gcp/gitlab-wif).
# A job's GitLab ID token is exchanged via sts:AssumeRoleWithWebIdentity
# for short-lived credentials of the ECR push role. No access keys.
# ---------------------------------------------------------------

resource "aws_iam_openid_connect_provider" "gitlab" {
  url            = local.issuer_url
  client_id_list = [var.audience]

  lifecycle {
    precondition {
      condition     = startswith(local.issuer_url, "https://")
      error_message = "GitLab external_url must be https:// (enable_https in aws/gitlab) for AWS OIDC."
    }
  }
}

resource "aws_iam_role" "ci_ecr_push" {
  name = "${var.prefix}-gitlab-ci-ecr-push"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.gitlab.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.issuer_host}:aud" = var.audience
          "${local.issuer_host}:sub" = [
            for b in var.allowed_branches :
            "project_path:${var.gitlab_project_path}:ref_type:branch:ref:${b}"
          ]
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "ci_ecr_push" {
  name = "${var.prefix}-gitlab-ci-ecr-push"
  role = aws_iam_role.ci_ecr_push.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # GetAuthorizationToken has no resource-level permissions.
        Sid      = "EcrAuth"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = ["*"]
      },
      {
        Sid    = "EcrPushPull"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
        ]
        Resource = [data.aws_ecr_repository.app.arn]
      },
    ]
  })
}
