# --- Runner instances (Spot ASG) ---

resource "aws_iam_role" "runner" {
  name = "${var.prefix}-gitlab-runner-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_instance_profile" "runner" {
  name = "${var.prefix}-gitlab-runner-profile"
  role = aws_iam_role.runner.name
}

# CI jobs push/pull images to ECR (reached via IMDS, hop limit 2).
resource "aws_iam_role_policy" "runner_ecr" {
  name = "${var.prefix}-gitlab-runner-ecr"
  role = aws_iam_role.runner.id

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
        Resource = var.ecr_repository_arns
      },
    ]
  })
}

# --- Runner Manager ---

resource "aws_iam_role" "manager" {
  name = "${var.prefix}-gitlab-manager-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_instance_profile" "manager" {
  name = "${var.prefix}-gitlab-manager-profile"
  role = aws_iam_role.manager.name
}

# fleeting-plugin-aws (v1.4.0) recommended policy, minus Standby/Start/Stop
# (suspend/resume unused) and GetPasswordData (Linux only).
# https://gitlab.com/gitlab-org/fleeting/plugins/aws
resource "aws_iam_role_policy" "manager" {
  name = "${var.prefix}-gitlab-manager"
  role = aws_iam_role.manager.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "RunnerAsgScale"
        Effect = "Allow"
        Action = [
          "autoscaling:SetDesiredCapacity",
          "autoscaling:SetInstanceProtection",
          "autoscaling:TerminateInstanceInAutoScalingGroup",
        ]
        Resource = [aws_autoscaling_group.runners.arn]
      },
      {
        # Describe calls have no resource-level permissions.
        Sid    = "Describe"
        Effect = "Allow"
        Action = [
          "autoscaling:DescribeAutoScalingGroups",
          "ec2:DescribeInstances",
          "ec2:DescribeSpotInstanceRequests",
        ]
        Resource = ["*"]
      },
      {
        # SSH keys may be pushed only to members of the runner ASG, and only
        # for the ubuntu user (the connector_config username).
        Sid      = "InstanceConnect"
        Effect   = "Allow"
        Action   = ["ec2-instance-connect:SendSSHPublicKey"]
        Resource = ["arn:aws:ec2:${var.region}:${data.aws_caller_identity.current.account_id}:instance/*"]
        Condition = {
          StringEquals = {
            "ec2:ResourceTag/aws:autoscaling:groupName" = aws_autoscaling_group.runners.name
            "ec2:osuser"                                = "ubuntu"
          }
        }
      },
      {
        Sid      = "RunnerToken"
        Effect   = "Allow"
        Action   = ["ssm:GetParameter"]
        Resource = [aws_ssm_parameter.runner_token.arn]
      },
    ]
  })
}
