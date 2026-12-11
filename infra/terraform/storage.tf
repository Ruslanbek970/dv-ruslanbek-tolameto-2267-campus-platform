# Backups of PostgreSQL (pg_dump), expired after var.backup_retention_days
resource "aws_s3_bucket" "backups" {
  bucket        = "${var.prefix}-backups"
  force_destroy = true
}

resource "aws_s3_bucket_lifecycle_configuration" "backups" {
  bucket = aws_s3_bucket.backups.id

  rule {
    id     = "expire-backups-after-${var.backup_retention_days}-days"
    status = "Enabled"
    filter {
      prefix = "postgres/"
    }
    expiration {
      days = var.backup_retention_days
    }
  }
}

# Attachments uploaded through the app (STORAGE_BACKEND=s3)
resource "aws_s3_bucket" "files" {
  bucket        = "${var.prefix}-files"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "backups" {
  bucket                  = aws_s3_bucket.backups.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_public_access_block" "files" {
  bucket                  = aws_s3_bucket.files.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "all" {
  for_each = { backups = aws_s3_bucket.backups.id, files = aws_s3_bucket.files.id }
  bucket   = each.value
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "all" {
  for_each = { backups = aws_s3_bucket.backups.id, files = aws_s3_bucket.files.id }
  bucket   = each.value
  versioning_configuration {
    status = "Suspended"
  }
}
