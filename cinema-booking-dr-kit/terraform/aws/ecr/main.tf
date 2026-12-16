# ECR repository for the CinemaBooking application image.
# Name must match the runner IAM policy pattern "repository/demo4-*"
# (terraform/aws/gitlab-runner, variable ecr_repository_arns).
resource "aws_ecr_repository" "app" {
  name = "${var.prefix}-${var.app_name}"

  # CI tags every image with the commit SHA. MUTABLE lets a pipeline re-run
  # for the same commit overwrite its own tag instead of failing.
  image_tag_mutability = "MUTABLE"

  # Basic scanning (OS packages) on every push. Second layer after Trivy in CI.
  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

# Keep the registry small: drop untagged layers and old builds.
resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images after ${var.untagged_expire_days} days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = var.untagged_expire_days
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep only the last ${var.keep_last_images} images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = var.keep_last_images
        }
        action = { type = "expire" }
      }
    ]
  })
}
