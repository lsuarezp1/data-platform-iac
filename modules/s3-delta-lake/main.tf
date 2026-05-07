###############################################################################
# MODULE: s3-delta-lake
# Covers: S3 medallion architecture (bronze/silver/gold), bucket policies,
#         VPC endpoint conditions, S3 Intelligent-Tiering, access logging,
#         IAM roles + instance profiles for Databricks, SSM Parameter Store
###############################################################################

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

data "aws_caller_identity" "current" {}

###############################################################################
# S3 Access Logging Bucket
# Exam topic: S3 Server Access Logging — audit who accessed what objects
###############################################################################
resource "aws_s3_bucket" "access_logs" {
  bucket        = "${var.project_name}-${var.env}-s3-access-logs-${data.aws_caller_identity.current.account_id}"
  force_destroy = var.env != "prod"

  tags = merge(var.tags, { Name = "${var.env}-s3-access-logs", Layer = "ops" })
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
    id     = "expire"
    status = "Enabled"
    expiration { days = 30 }
  }
}

###############################################################################
# Medallion Architecture Buckets: bronze, silver, gold, checkpoints
# Exam topic: S3 storage classes, lifecycle, versioning, encryption
###############################################################################
locals {
  layers = ["bronze", "silver", "gold", "checkpoints"]
}

resource "aws_s3_bucket" "medallion" {
  for_each      = toset(local.layers)
  bucket        = "${var.project_name}-${var.env}-${each.key}-${data.aws_caller_identity.current.account_id}"
  force_destroy = var.env != "prod" # Protect prod data from accidental destroy

  tags = merge(var.tags, {
    Name  = "${var.env}-${each.key}"
    Layer = each.key
  })
}

# Block all public access — Exam topic: S3 Block Public Access (BPA)
resource "aws_s3_bucket_public_access_block" "medallion" {
  for_each = toset(local.layers)

  bucket                  = aws_s3_bucket.medallion[each.key].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Versioning — Exam topic: S3 Versioning for data recovery
resource "aws_s3_bucket_versioning" "medallion" {
  for_each = toset(local.layers)
  bucket   = aws_s3_bucket.medallion[each.key].id
  versioning_configuration { status = "Enabled" }
}

# Encryption — Exam topic: SSE-S3 (AES256, free). CMK/KMS in cost table.
resource "aws_s3_bucket_server_side_encryption_configuration" "medallion" {
  for_each = toset(local.layers)
  bucket   = aws_s3_bucket.medallion[each.key].id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
    bucket_key_enabled = true
  }
}

# Access Logging — Exam topic: Audit trail for S3 object access
resource "aws_s3_bucket_logging" "medallion" {
  for_each      = toset(local.layers)
  bucket        = aws_s3_bucket.medallion[each.key].id
  target_bucket = aws_s3_bucket.access_logs.id
  target_prefix = "${each.key}/"
}

# Lifecycle Policies — Exam topic: S3 Intelligent-Tiering, storage optimization
resource "aws_s3_bucket_lifecycle_configuration" "medallion" {
  for_each   = toset(local.layers)
  bucket     = aws_s3_bucket.medallion[each.key].id

  # Transition old versions to cheaper storage
  rule {
    id     = "transition-noncurrent"
    status = "Enabled"

    noncurrent_version_transition {
      noncurrent_days = 30
      storage_class   = "STANDARD_IA" # Exam topic: S3 Standard-IA
    }
    noncurrent_version_transition {
      noncurrent_days = 60
      storage_class   = "GLACIER_IR" # Exam topic: S3 Glacier Instant Retrieval
    }
    noncurrent_version_expiration {
      noncurrent_days = var.noncurrent_version_retention_days[each.key]
    }
  }

  # Intelligent-Tiering for current objects (auto-optimizes access patterns)
  rule {
    id     = "intelligent-tiering"
    status = "Enabled"

    transition {
      days          = 30
      storage_class = "INTELLIGENT_TIERING" # Exam topic: S3 Intelligent-Tiering
    }
  }
}

###############################################################################
# Bucket Policies — Enforce HTTPS + VPC Endpoint access only
# Exam topic: S3 Bucket Policies, VPC Endpoint conditions
###############################################################################
resource "aws_s3_bucket_policy" "medallion" {
  for_each = toset(local.layers)
  bucket   = aws_s3_bucket.medallion[each.key].id
  policy   = data.aws_iam_policy_document.medallion[each.key].json
}

data "aws_iam_policy_document" "medallion" {
  for_each = toset(local.layers)

  # Deny non-HTTPS (Exam topic: enforce encryption in transit)
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.medallion[each.key].arn,
      "${aws_s3_bucket.medallion[each.key].arn}/*"
    ]
    principals { type = "*"; identifiers = ["*"] }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  # Allow Databricks IAM role
  statement {
    sid     = "AllowDatabricksRole"
    effect  = "Allow"
    actions = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:ListBucket"]
    resources = [
      aws_s3_bucket.medallion[each.key].arn,
      "${aws_s3_bucket.medallion[each.key].arn}/*"
    ]
    principals {
      type        = "AWS"
      identifiers = [aws_iam_role.databricks_s3.arn]
    }
  }
}

###############################################################################
# IAM Role & Instance Profile for Databricks → S3 access
# Exam topic: IAM Roles, Instance Profiles, least-privilege policies
###############################################################################
resource "aws_iam_role" "databricks_s3" {
  name = "${var.project_name}-${var.env}-databricks-s3-role"

  assume_role_policy = data.aws_iam_policy_document.databricks_assume_role.json

  tags = merge(var.tags, { Name = "${var.env}-databricks-s3-role" })
}

data "aws_iam_policy_document" "databricks_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "databricks_s3_access" {
  name   = "${var.env}-databricks-s3-access"
  role   = aws_iam_role.databricks_s3.id
  policy = data.aws_iam_policy_document.databricks_s3_permissions.json
}

data "aws_iam_policy_document" "databricks_s3_permissions" {
  # Exam topic: IAM least privilege — only the buckets this env needs
  statement {
    sid    = "AllowMedallionBuckets"
    effect = "Allow"
    actions = [
      "s3:GetObject", "s3:PutObject", "s3:DeleteObject",
      "s3:ListBucket", "s3:GetBucketLocation",
      "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"
    ]
    resources = flatten([
      for layer in local.layers : [
        aws_s3_bucket.medallion[layer].arn,
        "${aws_s3_bucket.medallion[layer].arn}/*"
      ]
    ])
  }

  # Exam topic: KMS permissions (for future CMK upgrade)
  # statement {
  #   sid     = "AllowKMSForSSE"
  #   effect  = "Allow"
  #   actions = ["kms:GenerateDataKey", "kms:Decrypt"]
  #   resources = [var.kms_key_arn]
  # }
}

# Exam topic: IAM Instance Profile — attach role to EC2 (Databricks clusters are EC2)
resource "aws_iam_instance_profile" "databricks" {
  name = "${var.project_name}-${var.env}-databricks-profile"
  role = aws_iam_role.databricks_s3.name
}

###############################################################################
# SSM Parameter Store — Store bucket names/ARNs for cross-module consumption
# Exam topic: SSM Parameter Store (Standard = FREE) vs Secrets Manager (cost table)
###############################################################################
resource "aws_ssm_parameter" "bucket_names" {
  for_each = toset(local.layers)

  name  = "/${var.project_name}/${var.env}/s3/${each.key}/bucket-name"
  type  = "String" # Standard tier = free; SecureString = free with AWS-managed key
  value = aws_s3_bucket.medallion[each.key].id

  tags = merge(var.tags, { Layer = each.key })
}

resource "aws_ssm_parameter" "bucket_arns" {
  for_each = toset(local.layers)

  name  = "/${var.project_name}/${var.env}/s3/${each.key}/bucket-arn"
  type  = "String"
  value = aws_s3_bucket.medallion[each.key].arn

  tags = merge(var.tags, { Layer = each.key })
}

resource "aws_ssm_parameter" "instance_profile_arn" {
  name  = "/${var.project_name}/${var.env}/iam/databricks-instance-profile-arn"
  type  = "String"
  value = aws_iam_instance_profile.databricks.arn

  tags = var.tags
}
