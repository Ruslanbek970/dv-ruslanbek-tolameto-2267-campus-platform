# S3 buckets are declared through a CloudFormation stack managed by Terraform.
# Why: the Learner Lab SCP denies s3:GetBucketObjectLockConfiguration, which the
# aws_s3_bucket resource reads on every refresh, so that resource can never finish.
# The stack is still created, changed and destroyed only by `terraform apply/destroy`.
locals {
  backup_bucket = "${var.prefix}-backups"
  files_bucket  = "${var.prefix}-files"
  private_bucket = {
    PublicAccessBlockConfiguration = {
      BlockPublicAcls       = true
      BlockPublicPolicy     = true
      IgnorePublicAcls      = true
      RestrictPublicBuckets = true
    }
    BucketEncryption = {
      ServerSideEncryptionConfiguration = [{
        ServerSideEncryptionByDefault = { SSEAlgorithm = "AES256" }
      }]
    }
  }
}

resource "aws_cloudformation_stack" "buckets" {
  name = "${var.prefix}-buckets"

  template_body = jsonencode({
    AWSTemplateFormatVersion = "2010-09-09"
    Description              = "Backup and attachment buckets for ${var.prefix} (managed by Terraform)"
    Resources = {
      # PostgreSQL backups (pg_dump), expired after var.backup_retention_days
      Backups = {
        Type           = "AWS::S3::Bucket"
        DeletionPolicy = "Delete"
        Properties = merge(local.private_bucket, {
          BucketName = local.backup_bucket
          LifecycleConfiguration = {
            Rules = [{
              Id               = "expire-backups-after-${var.backup_retention_days}-days"
              Status           = "Enabled"
              Prefix           = "postgres/"
              ExpirationInDays = var.backup_retention_days
            }]
          }
          Tags = [{ Key = "Name", Value = local.backup_bucket }]
        })
      }
      # Attachments uploaded through the app (STORAGE_BACKEND=s3)
      Files = {
        Type           = "AWS::S3::Bucket"
        DeletionPolicy = "Delete"
        Properties = merge(local.private_bucket, {
          BucketName = local.files_bucket
          Tags       = [{ Key = "Name", Value = local.files_bucket }]
        })
      }
    }
    Outputs = {
      BackupBucket = { Value = { Ref = "Backups" } }
      FilesBucket  = { Value = { Ref = "Files" } }
    }
  })
}

# terraform destroy must empty the buckets first (CloudFormation can't delete non-empty buckets)
resource "terraform_data" "empty_buckets_on_destroy" {
  input = [local.backup_bucket, local.files_bucket]

  provisioner "local-exec" {
    when    = destroy
    command = "for b in ${join(" ", self.input)}; do aws s3 rm \"s3://$b\" --recursive --only-show-errors || true; done"
  }

  depends_on = [aws_cloudformation_stack.buckets]
}
