resource "aws_launch_template" "runner" {
  name_prefix            = "${var.prefix}-gitlab-runner-"
  image_id               = data.aws_ami.ubuntu.id
  vpc_security_group_ids = [aws_security_group.runner.id]
  user_data              = base64encode(templatefile("${path.module}/templates/runner_user_data.sh.tftpl", {}))

  iam_instance_profile {
    name = aws_iam_instance_profile.runner.name
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
    # 1 hop: job containers (behind the docker bridge) cannot reach IMDS.
    # CI gets AWS access via GitLab OIDC instead (terraform/aws/gitlab-oidc).
    http_put_response_hop_limit = 1
  }

  block_device_mappings {
    device_name = "/dev/sda1" # Ubuntu root device

    ebs {
      volume_type           = "gp3"
      volume_size           = var.runner_root_volume_size
      encrypted             = true
      delete_on_termination = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = "${var.prefix}-gitlab-runner"
    }
  }

  tag_specifications {
    resource_type = "volume"
    tags = {
      Name = "${var.prefix}-gitlab-runner"
    }
  }
}

resource "aws_autoscaling_group" "runners" {
  name                = "${var.prefix}-gitlab-runners"
  min_size            = 0
  max_size            = var.runner_max_instances
  desired_capacity    = 0
  vpc_zone_identifier = data.terraform_remote_state.vpc.outputs.private_subnet_ids

  # fleeting-plugin-aws README (ASG setup): "Instance scale-in protection
  # should be enabled" and "Process AZRebalance should be suspended" -
  # gitlab-runner, not AWS, decides which instances to remove.
  # https://gitlab.com/gitlab-org/fleeting/plugins/aws
  protect_from_scale_in = true
  suspended_processes   = ["AZRebalance"]

  mixed_instances_policy {
    instances_distribution {
      on_demand_base_capacity                  = 0
      on_demand_percentage_above_base_capacity = 0 # 100% Spot
      spot_allocation_strategy                 = "price-capacity-optimized"
    }

    launch_template {
      launch_template_specification {
        launch_template_id = aws_launch_template.runner.id
        version            = "$Latest"
      }

      dynamic "override" {
        for_each = var.runner_instance_types
        content {
          instance_type = override.value
        }
      }
    }
  }

  tag {
    key                 = "Name"
    value               = "${var.prefix}-gitlab-runner"
    propagate_at_launch = true
  }

  lifecycle {
    # gitlab-runner (fleeting) owns the desired capacity; don't reset it.
    ignore_changes = [desired_capacity]
  }
}
