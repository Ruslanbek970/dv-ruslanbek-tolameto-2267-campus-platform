resource "aws_ecr_repository" "app" {
  name                 = "${var.prefix}-campus-app"
  image_tag_mutability = "IMMUTABLE" # a SHA or semver tag can never be overwritten
  force_delete         = true        # lets terraform destroy clean up (Learner Lab credits)

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

resource "aws_ecr_repository" "ops" {
  name                 = "${var.prefix}-campus-ops"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

resource "aws_ecr_lifecycle_policy" "keep_recent" {
  for_each   = { app = aws_ecr_repository.app.name, ops = aws_ecr_repository.ops.name }
  repository = each.value
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "keep the 30 most recent images"
      selection    = { tagStatus = "any", countType = "imageCountMoreThan", countNumber = 30 }
      action       = { type = "expire" }
    }]
  })
}
