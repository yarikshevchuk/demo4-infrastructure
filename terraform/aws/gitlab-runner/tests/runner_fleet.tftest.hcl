# T1: Spot runner fleet (SGs, runner IAM, launch template, ASG).
# Mock providers only: no real AWS or GitLab calls.

mock_provider "aws" {
  mock_data "aws_ami" {
    defaults = {
      id = "ami-0123456789abcdef0"
    }
  }
}

mock_provider "gitlab" {}

override_data {
  target = data.terraform_remote_state.vpc
  values = {
    outputs = {
      vpc_id             = "vpc-0123456789abcdef0"
      private_subnet_ids = ["subnet-private-a", "subnet-private-b"]
    }
  }
}

override_data {
  target = data.terraform_remote_state.gitlab
  values = {
    outputs = {
      gitlab_url          = "http://198.51.100.7"
      gitlab_server_sg_id = "sg-0server0000000000"
      gitlab_key_name     = "demo4-gitlab-server"
    }
  }
}

variables {
  gitlab_token = "glpat-dummy-test-token"
}

run "security" {
  assert {
    condition = (
      aws_security_group.manager.name == "demo4-gitlab-manager-sg" &&
      aws_security_group.manager.vpc_id == "vpc-0123456789abcdef0"
    )
    error_message = "Manager SG must be demo4-gitlab-manager-sg in the network VPC."
  }

  assert {
    condition = (
      aws_security_group.runner.name == "demo4-gitlab-runner-sg" &&
      aws_security_group.runner.vpc_id == "vpc-0123456789abcdef0"
    )
    error_message = "Runner SG must be demo4-gitlab-runner-sg in the network VPC."
  }

  assert {
    condition = (
      aws_vpc_security_group_ingress_rule.manager_ssh.security_group_id == aws_security_group.manager.id &&
      aws_vpc_security_group_ingress_rule.manager_ssh.ip_protocol == "tcp" &&
      aws_vpc_security_group_ingress_rule.manager_ssh.from_port == 22 &&
      aws_vpc_security_group_ingress_rule.manager_ssh.to_port == 22 &&
      aws_vpc_security_group_ingress_rule.manager_ssh.referenced_security_group_id == "sg-0server0000000000" &&
      aws_vpc_security_group_ingress_rule.manager_ssh.cidr_ipv4 == null
    )
    error_message = "Manager SSH ingress must be tcp/22 from the GitLab server SG only (no CIDR)."
  }

  assert {
    condition = (
      aws_vpc_security_group_ingress_rule.runner_ssh.security_group_id == aws_security_group.runner.id &&
      aws_vpc_security_group_ingress_rule.runner_ssh.ip_protocol == "tcp" &&
      aws_vpc_security_group_ingress_rule.runner_ssh.from_port == 22 &&
      aws_vpc_security_group_ingress_rule.runner_ssh.to_port == 22 &&
      aws_vpc_security_group_ingress_rule.runner_ssh.referenced_security_group_id == aws_security_group.manager.id &&
      aws_vpc_security_group_ingress_rule.runner_ssh.cidr_ipv4 == null
    )
    error_message = "Runner SSH ingress must be tcp/22 from the Manager SG only (no CIDR)."
  }

  assert {
    condition = (
      aws_vpc_security_group_egress_rule.manager_all.security_group_id == aws_security_group.manager.id &&
      aws_vpc_security_group_egress_rule.manager_all.ip_protocol == "-1" &&
      aws_vpc_security_group_egress_rule.manager_all.cidr_ipv4 == "0.0.0.0/0"
    )
    error_message = "Manager egress must allow all traffic to 0.0.0.0/0."
  }

  assert {
    condition = (
      aws_vpc_security_group_egress_rule.runner_all.security_group_id == aws_security_group.runner.id &&
      aws_vpc_security_group_egress_rule.runner_all.ip_protocol == "-1" &&
      aws_vpc_security_group_egress_rule.runner_all.cidr_ipv4 == "0.0.0.0/0"
    )
    error_message = "Runner egress must allow all traffic to 0.0.0.0/0."
  }
}

run "iam" {
  assert {
    condition     = aws_iam_instance_profile.runner.role == aws_iam_role.runner.name
    error_message = "Runner instance profile must wrap the runner role."
  }

  assert {
    condition     = aws_iam_role_policy.runner_ecr.role == aws_iam_role.runner.name || aws_iam_role_policy.runner_ecr.role == aws_iam_role.runner.id
    error_message = "ECR policy must be attached to the runner role."
  }

  # GetAuthorizationToken has no resource-level permissions: "*" is required.
  assert {
    condition = anytrue([
      for s in jsondecode(aws_iam_role_policy.runner_ecr.policy).Statement :
      s.Effect == "Allow" &&
      contains(flatten([s.Action]), "ecr:GetAuthorizationToken") &&
      toset(flatten([s.Resource])) == toset(["*"])
    ])
    error_message = "ECR policy must allow ecr:GetAuthorizationToken on \"*\"."
  }

  # Only GetAuthorizationToken may sit on "*".
  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_role_policy.runner_ecr.policy).Statement :
      toset(flatten([s.Action])) == toset(["ecr:GetAuthorizationToken"])
      if contains(flatten([s.Resource]), "*")
    ])
    error_message = "No ECR push/pull action may be granted on \"*\" (only GetAuthorizationToken)."
  }

  # Push/pull actions: all 7 granted, each only on var.ecr_repository_arns.
  assert {
    condition = (
      toset(flatten([
        for s in jsondecode(aws_iam_role_policy.runner_ecr.policy).Statement :
        flatten([s.Action])
        if s.Effect == "Allow" && toset(flatten([s.Resource])) == toset(var.ecr_repository_arns)
        ])) == toset([
        "ecr:BatchCheckLayerAvailability",
        "ecr:BatchGetImage",
        "ecr:GetDownloadUrlForLayer",
        "ecr:InitiateLayerUpload",
        "ecr:UploadLayerPart",
        "ecr:CompleteLayerUpload",
        "ecr:PutImage",
      ])
    )
    error_message = "The 7 ECR push/pull actions (and nothing else) must be allowed on var.ecr_repository_arns."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_role_policy.runner_ecr.policy).Statement :
      toset(flatten([s.Resource])) == toset(["*"]) ||
      toset(flatten([s.Resource])) == toset(var.ecr_repository_arns)
    ])
    error_message = "ECR policy statements may only target \"*\" (auth token) or var.ecr_repository_arns."
  }

  assert {
    condition     = var.ecr_repository_arns == tolist(["arn:aws:ecr:eu-central-1:513002790318:repository/demo4-*"])
    error_message = "ecr_repository_arns must default to the D1 placeholder demo4-* ARN."
  }
}

run "iam_custom_repos" {
  variables {
    ecr_repository_arns = [
      "arn:aws:ecr:eu-central-1:513002790318:repository/demo4-api",
      "arn:aws:ecr:eu-central-1:513002790318:repository/demo4-web",
    ]
  }

  assert {
    condition = anytrue([
      for s in jsondecode(aws_iam_role_policy.runner_ecr.policy).Statement :
      contains(flatten([s.Action]), "ecr:PutImage") &&
      toset(flatten([s.Resource])) == toset([
        "arn:aws:ecr:eu-central-1:513002790318:repository/demo4-api",
        "arn:aws:ecr:eu-central-1:513002790318:repository/demo4-web",
      ])
    ])
    error_message = "Push/pull resources must follow var.ecr_repository_arns."
  }
}

run "launch_template" {
  assert {
    condition     = aws_launch_template.runner.image_id == "ami-0123456789abcdef0"
    error_message = "Launch template must use the Ubuntu AMI from the data source."
  }

  assert {
    condition = (
      aws_launch_template.runner.metadata_options[0].http_endpoint == "enabled" &&
      aws_launch_template.runner.metadata_options[0].http_tokens == "required" &&
      aws_launch_template.runner.metadata_options[0].http_put_response_hop_limit == 2
    )
    error_message = "Launch template must require IMDSv2 with hop limit 2 (job containers need role creds)."
  }

  assert {
    condition = (
      aws_launch_template.runner.block_device_mappings[0].ebs[0].volume_type == "gp3" &&
      aws_launch_template.runner.block_device_mappings[0].ebs[0].volume_size == 30 &&
      tostring(aws_launch_template.runner.block_device_mappings[0].ebs[0].encrypted) == "true"
    )
    error_message = "Runner root volume must be gp3, 30 GB, encrypted."
  }

  assert {
    condition = (
      aws_launch_template.runner.iam_instance_profile[0].name == aws_iam_instance_profile.runner.name ||
      aws_launch_template.runner.iam_instance_profile[0].arn == aws_iam_instance_profile.runner.arn
    )
    error_message = "Launch template must use the runner instance profile."
  }

  assert {
    condition     = contains(aws_launch_template.runner.vpc_security_group_ids, aws_security_group.runner.id)
    error_message = "Launch template must attach the runner SG."
  }

  assert {
    condition     = can(regex("(?m)^[^#]*apt-get .*install -y .*docker-ce", base64decode(aws_launch_template.runner.user_data)))
    error_message = "Runner user_data must install docker-ce from the official Docker repo."
  }

  assert {
    condition     = can(regex("(?m)^[^#]*usermod -aG docker ubuntu", base64decode(aws_launch_template.runner.user_data)))
    error_message = "Runner user_data must add ubuntu to the docker group."
  }
}

run "asg" {
  # NOTE: lifecycle { ignore_changes = [desired_capacity] } cannot be
  # asserted by terraform test. Reviewer must check it in runners.tf.

  assert {
    condition     = aws_autoscaling_group.runners.name == "demo4-gitlab-runners"
    error_message = "ASG name must be demo4-gitlab-runners."
  }

  assert {
    condition = (
      aws_autoscaling_group.runners.min_size == 0 &&
      aws_autoscaling_group.runners.max_size == 3
    )
    error_message = "ASG must be min 0 / max 3."
  }

  assert {
    condition     = toset(aws_autoscaling_group.runners.vpc_zone_identifier) == toset(["subnet-private-a", "subnet-private-b"])
    error_message = "ASG must span both private subnets."
  }

  assert {
    condition = (
      aws_autoscaling_group.runners.mixed_instances_policy[0].instances_distribution[0].on_demand_base_capacity == 0 &&
      aws_autoscaling_group.runners.mixed_instances_policy[0].instances_distribution[0].on_demand_percentage_above_base_capacity == 0
    )
    error_message = "ASG must be 100% Spot (on-demand base 0, above base 0%)."
  }

  assert {
    condition     = aws_autoscaling_group.runners.mixed_instances_policy[0].instances_distribution[0].spot_allocation_strategy == "price-capacity-optimized"
    error_message = "Spot allocation strategy must be price-capacity-optimized."
  }

  assert {
    condition     = aws_autoscaling_group.runners.mixed_instances_policy[0].launch_template[0].launch_template_specification[0].launch_template_id == aws_launch_template.runner.id
    error_message = "ASG mixed instances policy must use the runner launch template."
  }

  assert {
    condition = (
      length(aws_autoscaling_group.runners.mixed_instances_policy[0].launch_template[0].override) == 3 &&
      toset([
        for o in aws_autoscaling_group.runners.mixed_instances_policy[0].launch_template[0].override : o.instance_type
      ]) == toset(["t3.medium", "t3a.medium", "t2.medium"])
    )
    error_message = "ASG overrides must be exactly t3.medium, t3a.medium, t2.medium."
  }

  # fleeting-plugin-aws docs: the runner owns instance lifecycle.
  assert {
    condition     = contains(aws_autoscaling_group.runners.suspended_processes, "AZRebalance")
    error_message = "ASG must suspend AZRebalance (fleeting-plugin-aws recommendation)."
  }

  assert {
    condition     = aws_autoscaling_group.runners.protect_from_scale_in == true
    error_message = "ASG must enable scale-in protection (fleeting-plugin-aws recommendation)."
  }
}

run "instance_types_not_empty" {
  command = plan

  variables {
    runner_instance_types = []
  }

  expect_failures = [var.runner_instance_types]
}
