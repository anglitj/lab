# The registry lives here, not with the cluster, because the cluster is destroyed
# after every session. Git still names an image tag that must exist next time.

# The backend image also holds the worker and the migrations; only the command differs.
# Encrypted with AWS's own key: a customer key costs US$1 a month.
#trivy:ignore:AWS-0033
resource "aws_ecr_repository" "app" {
  for_each = toset(["frontend", "backend"])

  name = "${var.project}/${each.key}"

  # Tags are commit SHAs. Immutable means a tag can never point at new content.
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

resource "aws_ecr_lifecycle_policy" "app" {
  for_each = aws_ecr_repository.app

  repository = each.value.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the 10 most recent images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}
