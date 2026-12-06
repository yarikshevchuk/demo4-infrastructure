# T2: Manager EC2, runner registration, SSM token, manager IAM, outputs.
# Mock providers only: no real AWS or GitLab calls.

mock_provider "aws" {
  mock_data "aws_ami" {
    defaults = {
      id = "ami-0123456789abcdef0"
    }
  }

  # iam.tf builds the Instance Connect ARN from the caller account ID.
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "513002790318"
    }
  }

  mock_data "aws_region" {
    defaults = {
      name   = "eu-central-1"
      region = "eu-central-1"
    }
  }

  mock_resource "aws_autoscaling_group" {
    defaults = {
      arn = "arn:aws:autoscaling:eu-central-1:513002790318:autoScalingGroup:00000000-0000-0000-0000-000000000000:autoScalingGroupName/demo4-gitlab-runners"
    }
  }

  mock_resource "aws_ssm_parameter" {
    defaults = {
      arn = "arn:aws:ssm:eu-central-1:513002790318:parameter/demo4/gitlab/runner-token"
    }
  }

  mock_resource "aws_instance" {
    defaults = {
      private_ip = "10.0.11.10"
    }
  }
}

mock_provider "gitlab" {
  mock_resource "gitlab_user_runner" {
    defaults = {
      id    = "42"
      token = "glrt-MOCKSECRET"
    }
  }
}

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

run "registration" {
  assert {
    condition     = gitlab_user_runner.this.runner_type == "instance_type"
    error_message = "Runner must be registered as runner_type instance_type."
  }

  assert {
    condition     = toset(gitlab_user_runner.this.tag_list) == toset(["aws", "docker", "spot"])
    error_message = "Runner tags must be exactly aws, docker, spot."
  }

  assert {
    condition     = gitlab_user_runner.this.untagged == true
    error_message = "Runner must pick up untagged jobs (untagged = true)."
  }

  assert {
    condition     = gitlab_user_runner.this.description == "demo4-spot-runner"
    error_message = "Runner description must be demo4-spot-runner."
  }
}

run "ssm" {
  assert {
    condition     = aws_ssm_parameter.runner_token.name == "/demo4/gitlab/runner-token"
    error_message = "SSM parameter name must be /demo4/gitlab/runner-token."
  }

  assert {
    condition     = aws_ssm_parameter.runner_token.type == "SecureString"
    error_message = "SSM parameter must be a SecureString."
  }

  assert {
    condition     = aws_ssm_parameter.runner_token.value == "glrt-MOCKSECRET"
    error_message = "SSM parameter value must be the gitlab_user_runner.this token."
  }
}

run "manager_instance" {
  assert {
    condition     = aws_instance.manager.ami == "ami-0123456789abcdef0"
    error_message = "Manager must use the Ubuntu AMI from the data source."
  }

  assert {
    condition     = aws_instance.manager.instance_type == "t3.micro"
    error_message = "Manager instance type must be t3.micro."
  }

  assert {
    condition     = aws_instance.manager.subnet_id == "subnet-private-a"
    error_message = "Manager must be in private_subnet_ids[0]."
  }

  assert {
    condition     = aws_instance.manager.associate_public_ip_address == false
    error_message = "Manager must not get a public IP."
  }

  assert {
    condition = (
      aws_instance.manager.metadata_options[0].http_endpoint == "enabled" &&
      aws_instance.manager.metadata_options[0].http_tokens == "required"
    )
    error_message = "Manager must require IMDSv2 (http_tokens = required)."
  }

  assert {
    condition = (
      aws_instance.manager.root_block_device[0].volume_type == "gp3" &&
      tostring(aws_instance.manager.root_block_device[0].encrypted) == "true"
    )
    error_message = "Manager root volume must be gp3 and encrypted."
  }

  assert {
    condition     = aws_instance.manager.root_block_device[0].volume_size == 20
    error_message = "Manager root volume must be 20 GB (gitlab-runner + helper images + snap)."
  }

  # Not assertable here (meta-arguments are not exposed to tests), so
  # covered by review only: depends_on = [aws_iam_role_policy.manager]
  # and lifecycle replace_triggered_by = [gitlab_user_runner.this.id].

  assert {
    condition     = aws_instance.manager.key_name == "demo4-gitlab-server"
    error_message = "Manager key_name must be the remote gitlab_key_name."
  }

  assert {
    condition     = toset(aws_instance.manager.vpc_security_group_ids) == toset([aws_security_group.manager.id])
    error_message = "Manager must attach exactly the manager SG."
  }

  assert {
    condition     = aws_instance.manager.iam_instance_profile == aws_iam_instance_profile.manager.name
    error_message = "Manager must use the manager instance profile."
  }
}

run "manager_iam" {
  assert {
    condition = anytrue([
      for s in jsondecode(aws_iam_role.manager.assume_role_policy).Statement :
      s.Effect == "Allow" &&
      s.Principal.Service == "ec2.amazonaws.com" &&
      contains(flatten([s.Action]), "sts:AssumeRole")
    ])
    error_message = "Manager role must be assumable by ec2.amazonaws.com."
  }

  assert {
    condition     = aws_iam_instance_profile.manager.role == aws_iam_role.manager.name
    error_message = "Manager instance profile must wrap the manager role."
  }

  # aws_iam_role id == name; accept either reference.
  assert {
    condition     = aws_iam_role_policy.manager.role == aws_iam_role.manager.name || aws_iam_role_policy.manager.role == aws_iam_role.manager.id
    error_message = "Manager policy must be attached to the manager role."
  }

  # Statement A: ASG mutations on the runner ASG ARN only.
  assert {
    condition = anytrue([
      for s in jsondecode(aws_iam_role_policy.manager.policy).Statement :
      s.Effect == "Allow" &&
      toset(flatten([s.Action])) == toset([
        "autoscaling:SetDesiredCapacity",
        "autoscaling:SetInstanceProtection",
        "autoscaling:TerminateInstanceInAutoScalingGroup",
      ]) &&
      toset(flatten([s.Resource])) == toset([aws_autoscaling_group.runners.arn])
    ])
    error_message = "Statement A: SetDesiredCapacity, SetInstanceProtection, TerminateInstanceInAutoScalingGroup must be allowed on the runner ASG ARN only."
  }

  # Statement B: describe calls (cannot be resource-scoped).
  assert {
    condition = anytrue([
      for s in jsondecode(aws_iam_role_policy.manager.policy).Statement :
      s.Effect == "Allow" &&
      toset(flatten([s.Action])) == toset([
        "autoscaling:DescribeAutoScalingGroups",
        "ec2:DescribeInstances",
        "ec2:DescribeSpotInstanceRequests",
      ]) &&
      toset(flatten([s.Resource])) == toset(["*"])
    ])
    error_message = "Statement B: DescribeAutoScalingGroups, DescribeInstances, DescribeSpotInstanceRequests must be allowed on \"*\"."
  }

  # Statement C: Instance Connect only on runner-ASG members.
  assert {
    condition = anytrue([
      for s in jsondecode(aws_iam_role_policy.manager.policy).Statement :
      s.Effect == "Allow" &&
      toset(flatten([s.Action])) == toset(["ec2-instance-connect:SendSSHPublicKey"]) &&
      toset(flatten([s.Resource])) == toset(["arn:aws:ec2:eu-central-1:513002790318:instance/*"]) &&
      try(s.Condition.StringEquals["ec2:ResourceTag/aws:autoscaling:groupName"], null) == aws_autoscaling_group.runners.name &&
      try(s.Condition.StringEquals["ec2:osuser"], null) == "ubuntu"
    ])
    error_message = "Statement C: SendSSHPublicKey must be allowed on arn:aws:ec2:<region>:<account>:instance/* with StringEquals ec2:ResourceTag/aws:autoscaling:groupName = runner ASG name and ec2:osuser = ubuntu."
  }

  # Statement D: read the runner token parameter only.
  assert {
    condition = anytrue([
      for s in jsondecode(aws_iam_role_policy.manager.policy).Statement :
      s.Effect == "Allow" &&
      toset(flatten([s.Action])) == toset(["ssm:GetParameter"]) &&
      toset(flatten([s.Resource])) == toset([aws_ssm_parameter.runner_token.arn])
    ])
    error_message = "Statement D: ssm:GetParameter must be allowed on the runner-token parameter ARN only."
  }

  # Only the 3 describe actions may sit on "*".
  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_role_policy.manager.policy).Statement :
      length(setsubtract(toset(flatten([s.Action])), toset([
        "autoscaling:DescribeAutoScalingGroups",
        "ec2:DescribeInstances",
        "ec2:DescribeSpotInstanceRequests",
      ]))) == 0
      if contains(flatten([s.Resource]), "*")
    ])
    error_message = "No Set/Terminate/SendSSHPublicKey/GetParameter action may be granted on \"*\"."
  }

  # Exactly the 8 actions of A-D, nothing else (no Standby, Start/Stop,
  # GetPasswordData, wildcards).
  assert {
    condition = toset(flatten([
      for s in jsondecode(aws_iam_role_policy.manager.policy).Statement :
      flatten([s.Action])
      ])) == toset([
      "autoscaling:SetDesiredCapacity",
      "autoscaling:SetInstanceProtection",
      "autoscaling:TerminateInstanceInAutoScalingGroup",
      "autoscaling:DescribeAutoScalingGroups",
      "ec2:DescribeInstances",
      "ec2:DescribeSpotInstanceRequests",
      "ec2-instance-connect:SendSSHPublicKey",
      "ssm:GetParameter",
    ])
    error_message = "Manager policy must grant exactly the actions of statements A-D and nothing else."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_role_policy.manager.policy).Statement :
      s.Effect == "Allow"
    ])
    error_message = "Manager policy statements must all be Allow."
  }
}

run "user_data" {
  assert {
    condition     = can(regex("(?m)^set -euo pipefail$", aws_instance.manager.user_data))
    error_message = "Manager user_data must run with set -euo pipefail."
  }

  assert {
    condition     = strcontains(aws_instance.manager.user_data, "/var/log/gitlab-manager-install.log")
    error_message = "Manager user_data must log to /var/log/gitlab-manager-install.log."
  }

  assert {
    condition     = strcontains(aws_instance.manager.user_data, "packages.gitlab.com")
    error_message = "Manager user_data must install gitlab-runner from the packages.gitlab.com repo."
  }

  assert {
    condition     = can(regex("(?m)^[^#]*gitlab-runner fleeting install", aws_instance.manager.user_data))
    error_message = "Manager user_data must run `gitlab-runner fleeting install`."
  }

  assert {
    condition = (
      can(regex("(?m)^[^#]*aws ssm get-parameter", aws_instance.manager.user_data)) &&
      can(regex("(?m)^[^#]*--with-decryption", aws_instance.manager.user_data)) &&
      strcontains(aws_instance.manager.user_data, "/demo4/gitlab/runner-token")
    )
    error_message = "Manager user_data must read /demo4/gitlab/runner-token from SSM with --with-decryption at boot."
  }

  # No runner token of any kind in user_data; config.toml takes it from
  # the shell variable filled by `aws ssm get-parameter` at boot.
  assert {
    condition = (
      !strcontains(aws_instance.manager.user_data, "glrt-") &&
      can(regex("(?m)^[ \\t]*token[ \\t]*=[ \\t]*\"\\$\\{?RUNNER_TOKEN\\}?\"[ \\t]*$", aws_instance.manager.user_data)) &&
      can(regex("(?m)^[ \\t]*RUNNER_TOKEN=\"\\$\\(aws ssm get-parameter", aws_instance.manager.user_data))
    )
    error_message = "user_data must not contain a runner token (glrt-); config.toml token must be $RUNNER_TOKEN read from SSM."
  }

  assert {
    condition = (
      length(split("cat > /etc/gitlab-runner/config.toml", aws_instance.manager.user_data)) == 2 &&
      can(regex("(?m)^umask 077$", split("cat > /etc/gitlab-runner/config.toml", aws_instance.manager.user_data)[0]))
    )
    error_message = "umask 077 must be set before config.toml is written (written exactly once)."
  }

  assert {
    condition     = !can(regex("(?m)^[^#]*set[ \\t]+(-[A-Za-z]*x|-o[ \\t]+xtrace)", aws_instance.manager.user_data))
    error_message = "user_data must not enable xtrace (set -x would log the runner token)."
  }

  # cloud-init may run without HOME; fleeting install and snap aws need it.
  assert {
    condition = (
      length(split("gitlab-runner fleeting install", aws_instance.manager.user_data)) >= 2 &&
      can(regex("(?m)^export HOME=/root$", split("snap install", aws_instance.manager.user_data)[0])) &&
      can(regex("(?m)^export HOME=/root$", split("gitlab-runner fleeting install", aws_instance.manager.user_data)[0]))
    )
    error_message = "user_data must export HOME=/root before snap install and gitlab-runner fleeting install."
  }

  assert {
    condition     = can(regex("(?m)^\\s*concurrent\\s*=\\s*3\\s*$", aws_instance.manager.user_data))
    error_message = "config.toml must set concurrent = 3."
  }

  assert {
    condition = (
      can(regex("(?m)^\\s*name\\s*=\\s*\"demo4-spot-runner\"\\s*$", aws_instance.manager.user_data)) &&
      can(regex("(?m)^\\s*url\\s*=\\s*\"http://198\\.51\\.100\\.7/?\"\\s*$", aws_instance.manager.user_data))
    )
    error_message = "config.toml [[runners]] must be named demo4-spot-runner with url = the remote gitlab_url."
  }

  assert {
    condition     = can(regex("(?m)^\\s*executor\\s*=\\s*\"docker-autoscaler\"\\s*$", aws_instance.manager.user_data))
    error_message = "config.toml executor must be docker-autoscaler."
  }

  assert {
    condition     = can(regex("(?m)^\\s*image\\s*=\\s*\"alpine:latest\"\\s*$", aws_instance.manager.user_data))
    error_message = "config.toml default image must be alpine:latest."
  }

  assert {
    condition     = can(regex("(?m)^\\s*plugin\\s*=\\s*\"aws:1\\.4\\.0\"\\s*$", aws_instance.manager.user_data))
    error_message = "config.toml autoscaler plugin must be pinned to aws:1.4.0."
  }

  assert {
    condition = (
      can(regex("(?m)^\\s*capacity_per_instance\\s*=\\s*1\\s*$", aws_instance.manager.user_data)) &&
      can(regex("(?m)^\\s*max_use_count\\s*=\\s*10\\s*$", aws_instance.manager.user_data)) &&
      can(regex("(?m)^\\s*max_instances\\s*=\\s*3\\s*$", aws_instance.manager.user_data))
    )
    error_message = "config.toml autoscaler must set capacity_per_instance = 1, max_use_count = 10, max_instances = 3."
  }

  assert {
    condition     = can(regex("(?m)^\\s*instance_ready_command\\s*=\\s*\"cloud-init status --wait\"\\s*$", aws_instance.manager.user_data))
    error_message = "config.toml must set instance_ready_command = \"cloud-init status --wait\"."
  }

  # Section nesting: each key must sit under its header, with no other
  # [header] line in between.
  assert {
    condition = (
      can(regex("(?m)^[ \\t]*\\[runners\\.autoscaler\\.plugin_config\\][ \\t]*$(?:\\n[ \\t]*(?:[^ \\t\\n\\[][^\\n]*)?)*?\\n[ \\t]*name[ \\t]*=[ \\t]*\"demo4-gitlab-runners\"[ \\t]*$", aws_instance.manager.user_data)) &&
      can(regex("(?m)^[ \\t]*\\[runners\\.autoscaler\\.plugin_config\\][ \\t]*$(?:\\n[ \\t]*(?:[^ \\t\\n\\[][^\\n]*)?)*?\\n[ \\t]*region[ \\t]*=[ \\t]*\"eu-central-1\"[ \\t]*$", aws_instance.manager.user_data))
    )
    error_message = "config.toml [runners.autoscaler.plugin_config] must name the runner ASG and region eu-central-1."
  }

  assert {
    condition = (
      can(regex("(?m)^[ \\t]*\\[runners\\.autoscaler\\.connector_config\\][ \\t]*$(?:\\n[ \\t]*(?:[^ \\t\\n\\[][^\\n]*)?)*?\\n[ \\t]*username[ \\t]*=[ \\t]*\"ubuntu\"[ \\t]*$", aws_instance.manager.user_data)) &&
      can(regex("(?m)^[ \\t]*\\[runners\\.autoscaler\\.connector_config\\][ \\t]*$(?:\\n[ \\t]*(?:[^ \\t\\n\\[][^\\n]*)?)*?\\n[ \\t]*use_external_addr[ \\t]*=[ \\t]*false[ \\t]*$", aws_instance.manager.user_data)) &&
      can(regex("(?m)^[ \\t]*\\[runners\\.autoscaler\\.connector_config\\][ \\t]*$(?:\\n[ \\t]*(?:[^ \\t\\n\\[][^\\n]*)?)*?\\n[ \\t]*protocol[ \\t]*=[ \\t]*\"ssh\"[ \\t]*$", aws_instance.manager.user_data))
    )
    error_message = "config.toml [runners.autoscaler.connector_config] must set username ubuntu, use_external_addr = false, protocol = \"ssh\"."
  }

  assert {
    condition = (
      can(regex("(?m)^[ \\t]*\\[\\[runners\\.autoscaler\\.policy\\]\\][ \\t]*$(?:\\n[ \\t]*(?:[^ \\t\\n\\[][^\\n]*)?)*?\\n[ \\t]*idle_count[ \\t]*=[ \\t]*0[ \\t]*$", aws_instance.manager.user_data)) &&
      can(regex("(?m)^[ \\t]*\\[\\[runners\\.autoscaler\\.policy\\]\\][ \\t]*$(?:\\n[ \\t]*(?:[^ \\t\\n\\[][^\\n]*)?)*?\\n[ \\t]*idle_time[ \\t]*=[ \\t]*\"20m\"[ \\t]*$", aws_instance.manager.user_data))
    )
    error_message = "config.toml [[runners.autoscaler.policy]] must set idle_count = 0 and idle_time = \"20m\"."
  }
}

# max_instances has a single source of truth: var.runner_max_instances.
run "user_data_max_instances" {
  variables {
    runner_max_instances = 5
  }

  assert {
    condition     = can(regex("(?m)^\\s*max_instances\\s*=\\s*5\\s*$", aws_instance.manager.user_data))
    error_message = "config.toml max_instances must follow var.runner_max_instances."
  }

  assert {
    condition     = aws_autoscaling_group.runners.max_size == 5
    error_message = "ASG max_size must follow var.runner_max_instances."
  }
}

run "outputs" {
  assert {
    condition     = output.manager_private_ip == "10.0.11.10"
    error_message = "manager_private_ip must be aws_instance.manager.private_ip."
  }

  assert {
    condition     = output.runner_asg_name == "demo4-gitlab-runners"
    error_message = "runner_asg_name must be the runner ASG name."
  }

  assert {
    condition     = output.runner_sg_id == aws_security_group.runner.id
    error_message = "runner_sg_id must be aws_security_group.runner.id."
  }

  assert {
    condition     = output.runner_role_arn == aws_iam_role.runner.arn
    error_message = "runner_role_arn must be aws_iam_role.runner.arn."
  }

  assert {
    condition     = output.gitlab_runner_id == "42"
    error_message = "gitlab_runner_id must be gitlab_user_runner.this.id."
  }
}
