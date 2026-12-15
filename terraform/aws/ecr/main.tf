# ECR repository for the CinemaBooking application image.
# CI pushes here through the GitLab OIDC role (terraform/aws/gitlab-oidc,
# variable ecr_repository_name).
resource "aws_ecr_repository" "app" {
  name = "${var.prefix}-${var.app_name}"

  # CI tags every image with the commit SHA. MUTABLE lets a pipeline re-run
  # for the same commit overwrite its own tag instead of failing.
  image_tag_mutability = "MUTABLE"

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
