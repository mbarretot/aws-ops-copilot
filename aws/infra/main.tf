# AWS Ops Copilot lab foundation (Phase 1): encryption, runbooks bucket,
# approvals topic and log group. IAM lives in iam.tf; the managed plane (KB, Lambdas, Gateway, Runtime) is in its own files.

data "aws_caller_identity" "current" {}

locals {
  name       = var.prefix
  account_id = data.aws_caller_identity.current.account_id
}

resource "aws_kms_key" "main" {
  description             = "${local.name} lab CMK (runbooks bucket, approvals topic)"
  enable_key_rotation     = true
  deletion_window_in_days = 7 # minimum; lab keys are ephemeral
}

resource "aws_kms_alias" "main" {
  name          = "alias/${local.name}"
  target_key_id = aws_kms_key.main.key_id
}

resource "aws_s3_bucket" "runbooks" {
  bucket        = "${local.name}-runbooks-${local.account_id}"
  force_destroy = true # ephemeral lab: teardown must not be blocked by objects
}

resource "aws_s3_bucket_public_access_block" "runbooks" {
  bucket                  = aws_s3_bucket.runbooks.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "runbooks" {
  bucket = aws_s3_bucket.runbooks.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "runbooks" {
  bucket = aws_s3_bucket.runbooks.id
  rule {
    bucket_key_enabled = true
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.main.arn
    }
  }
}

resource "aws_sns_topic" "approvals" {
  name              = "${local.name}-approvals"
  kms_master_key_id = aws_kms_key.main.arn
}

# Default (service-managed) log encryption: a CMK would need a logs.amazonaws.com key policy.
resource "aws_cloudwatch_log_group" "main" {
  name              = "/${local.name}/functions"
  retention_in_days = var.log_retention_days
}
