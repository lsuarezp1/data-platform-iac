###############################################################################
# MODULE: databricks-workspace
# Covers: Databricks E2/MWS workspace, cross-account IAM role, cluster policy
#         (auto-termination + worker caps = zero idle cost)
###############################################################################

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    databricks = {
      source  = "databricks/databricks"
      version = "~> 1.0"
    }
  }
}

###############################################################################
# Cross-Account IAM Role — Databricks control plane → customer VPC
# Exam topic: Cross-account IAM roles, external ID (confused deputy prevention)
###############################################################################
data "databricks_aws_assume_role_policy" "main" {
  external_id = var.databricks_account_id
}

resource "aws_iam_role" "cross_account" {
  name               = "${var.project_name}-${var.env}-databricks-xacct-role"
  assume_role_policy = data.databricks_aws_assume_role_policy.main.json

  tags = merge(var.tags, { Name = "${var.env}-databricks-xacct-role" })
}

data "databricks_aws_crossaccount_policy" "main" {}

resource "aws_iam_role_policy" "cross_account" {
  name   = "${var.env}-databricks-crossaccount-policy"
  role   = aws_iam_role.cross_account.id
  policy = data.databricks_aws_crossaccount_policy.main.json
}

###############################################################################
# DBFS Root S3 Bucket (required by Databricks workspace)
# Exam topic: S3 private buckets, encryption, BPA
###############################################################################
data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "dbfs_root" {
  bucket        = "${var.project_name}-${var.env}-dbfs-root-${data.aws_caller_identity.current.account_id}"
  force_destroy = var.env != "prod"
  tags          = merge(var.tags, { Name = "${var.env}-dbfs-root" })
}

resource "aws_s3_bucket_public_access_block" "dbfs_root" {
  bucket                  = aws_s3_bucket.dbfs_root.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "dbfs_root" {
  bucket = aws_s3_bucket.dbfs_root.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_versioning" "dbfs_root" {
  bucket = aws_s3_bucket.dbfs_root.id
  versioning_configuration { status = "Enabled" }
}

data "databricks_aws_bucket_policy" "dbfs_root" {
  bucket = aws_s3_bucket.dbfs_root.bucket
}

resource "aws_s3_bucket_policy" "dbfs_root" {
  bucket = aws_s3_bucket.dbfs_root.id
  policy = data.databricks_aws_bucket_policy.dbfs_root.json
}

###############################################################################
# Databricks MWS — Network Configuration, Storage, Credentials, Workspace
###############################################################################
resource "databricks_mws_networks" "main" {
  provider           = databricks.mws
  account_id         = var.databricks_account_id
  network_name       = "${var.env}-network"
  security_group_ids = [var.security_group_id]
  subnet_ids         = var.private_subnet_ids
  vpc_id             = var.vpc_id
}

resource "databricks_mws_storage_configurations" "main" {
  provider                   = databricks.mws
  account_id                 = var.databricks_account_id
  storage_configuration_name = "${var.env}-storage"
  bucket_name                = aws_s3_bucket.dbfs_root.bucket
}

resource "databricks_mws_credentials" "main" {
  provider         = databricks.mws
  account_id       = var.databricks_account_id
  credentials_name = "${var.env}-credentials"
  role_arn         = aws_iam_role.cross_account.arn
}

resource "databricks_mws_workspaces" "main" {
  provider       = databricks.mws
  account_id     = var.databricks_account_id
  workspace_name = "${var.project_name}-${var.env}"
  aws_region     = var.aws_region

  credentials_id           = databricks_mws_credentials.main.credentials_id
  storage_configuration_id = databricks_mws_storage_configurations.main.storage_configuration_id
  network_id               = databricks_mws_networks.main.network_id

  # Deploy into private subnets (best practice)
  deployment_name = "${var.project_name}-${var.env}"
}

###############################################################################
# Cluster Policy — Enforce auto-termination + worker caps (zero idle cost)
# Exam topic: Governance controls, resource constraints
###############################################################################
resource "databricks_cluster_policy" "cost_control" {
  provider = databricks.workspace
  name     = "${var.env}-cost-control-policy"

  definition = jsonencode({
    "autotermination_minutes" = {
      "type"  = "fixed"
      "value" = 30       # Auto-terminate after 30 min idle — zero idle DBU cost
    }
    "num_workers" = {
      "type"       = "range"
      "minValue"   = 0
      "maxValue"   = var.max_workers
      "defaultValue" = 1
    }
    "spark_version" = {
      "type"  = "unlimited"
      "isOptional" = true
    }
    # Spot instances to minimize EC2 cost
    "aws_attributes.availability" = {
      "type"  = "fixed"
      "value" = "SPOT_WITH_FALLBACK"
    }
    "node_type_id" = {
      "type"  = "allowlist"
      "values" = var.allowed_node_types
    }
  })
}

###############################################################################
# SSM — Store workspace URL for downstream use
###############################################################################
resource "aws_ssm_parameter" "workspace_url" {
  name  = "/${var.project_name}/${var.env}/databricks/workspace-url"
  type  = "String"
  value = databricks_mws_workspaces.main.workspace_url

  tags = var.tags
}

resource "aws_ssm_parameter" "workspace_id" {
  name  = "/${var.project_name}/${var.env}/databricks/workspace-id"
  type  = "String"
  value = databricks_mws_workspaces.main.workspace_id

  tags = var.tags
}
