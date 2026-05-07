###############################################################################
# BOOTSTRAP — Remote State Backend
# Provisions S3 bucket (versioned, encrypted, private) + DynamoDB lock table.
# Run ONCE manually before any environment: terraform init && terraform apply
###############################################################################

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "data-platform-iac"
      ManagedBy   = "terraform"
      Component   = "bootstrap"
      Owner       = var.owner
    }
  }
}

###############################################################################
# KMS key for S3 state bucket encryption (AWS-managed = free, CMK = cost table)
###############################################################################
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

###############################################################################
# S3 — Remote State Bucket
###############################################################################
resource "aws_s3_bucket" "terraform_state" {
  bucket        = "${var.project_name}-tfstate-${data.aws_caller_identity.current.account_id}"
  force_destroy = false # Protect state from accidental deletion

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id
  versioning_configuration {
    status = "Enabled" # Exam topic: S3 Versioning — recover corrupted state
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256" # S3-SSE (free). CMK/KMS in cost table.
    }
    bucket_key_enabled = true # Reduces KMS API calls if you later switch to KMS
  }
}

resource "aws_s3_bucket_public_access_block" "terraform_state" {
  bucket                  = aws_s3_bucket.terraform_state.id
  block_public_acls       = true  # Exam topic: S3 Block Public Access
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    id     = "expire-old-state-versions"
    status = "Enabled"

    # Exam topic: S3 Lifecycle Policies — cost optimization
    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    # Move stale versions to cheaper storage before deletion
    noncurrent_version_transition {
      noncurrent_days = 30
      storage_class   = "STANDARD_IA"
    }
  }
}

resource "aws_s3_bucket_policy" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id
  policy = data.aws_iam_policy_document.terraform_state_bucket_policy.json
}

data "aws_iam_policy_document" "terraform_state_bucket_policy" {
  # Exam topic: S3 Bucket Policy — enforce HTTPS-only access
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.terraform_state.arn,
      "${aws_s3_bucket.terraform_state.arn}/*"
    ]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  # Exam topic: IAM — least-privilege access; only allow owner account
  statement {
    sid     = "AllowOwnerAccountOnly"
    effect  = "Allow"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.terraform_state.arn,
      "${aws_s3_bucket.terraform_state.arn}/*"
    ]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }
}

###############################################################################
# S3 — Access Logging Bucket (Exam topic: S3 Server Access Logging)
###############################################################################
resource "aws_s3_bucket" "access_logs" {
  bucket        = "${var.project_name}-tfstate-logs-${data.aws_caller_identity.current.account_id}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "access_logs" {
  bucket                  = aws_s3_bucket.access_logs.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "access_logs" {
  bucket = aws_s3_bucket.access_logs.id
  rule {
    id     = "expire-logs"
    status = "Enabled"
    expiration { days = 30 }
  }
}

resource "aws_s3_bucket_logging" "terraform_state" {
  bucket        = aws_s3_bucket.terraform_state.id
  target_bucket = aws_s3_bucket.access_logs.id
  target_prefix = "state-bucket-logs/"
}

###############################################################################
# DynamoDB — State Lock Table (Exam topic: DynamoDB + on-demand billing)
###############################################################################
resource "aws_dynamodb_table" "terraform_lock" {
  name         = "${var.project_name}-tfstate-lock"
  billing_mode = "PAY_PER_REQUEST" # Zero cost at rest — no provisioned capacity
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }

  # Exam topic: DynamoDB Point-in-Time Recovery (PITR)
  point_in_time_recovery {
    enabled = true
  }

  # Exam topic: DynamoDB encryption at rest (AWS-owned key = free)
  server_side_encryption {
    enabled = true
  }

  tags = {
    Name = "${var.project_name}-tfstate-lock"
  }
}
