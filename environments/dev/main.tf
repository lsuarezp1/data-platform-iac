###############################################################################
# ENVIRONMENT: dev
# Wires together all modules for the Development environment
###############################################################################

terraform {
  required_version = ">= 1.6.0"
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

provider "aws" {
  region = var.aws_region
  default_tags {
    tags = local.common_tags
  }
}

# Databricks account-level provider (MWS)
provider "databricks" {
  alias     = "mws"
  host      = "https://accounts.cloud.databricks.com"
  account_id = var.databricks_account_id
  client_id  = var.databricks_client_id
  client_secret = var.databricks_client_secret
}

# Databricks workspace-level provider (cluster policies, etc.)
provider "databricks" {
  alias = "workspace"
  host  = module.databricks.workspace_url
  client_id     = var.databricks_client_id
  client_secret = var.databricks_client_secret
}

data "aws_caller_identity" "current" {}

locals {
  env = "dev"
  common_tags = {
    Project     = "data-platform-iac"
    Environment = local.env
    ManagedBy   = "terraform"
    Owner       = "lsuarezp1"
    CostCenter  = "engineering"
  }
}

###############################################################################
# Modules
###############################################################################
module "networking" {
  source = "../../modules/networking"

  env            = local.env
  aws_region     = var.aws_region
  aws_account_id = data.aws_caller_identity.current.account_id
  vpc_cidr       = var.vpc_cidr
  project_name   = "data-platform-iac"
  flow_log_retention_days = 14 # Shorter in dev to save cost
  tags           = local.common_tags
}

module "s3_delta_lake" {
  source = "../../modules/s3-delta-lake"

  env          = local.env
  project_name = "data-platform-iac"
  tags         = local.common_tags

  noncurrent_version_retention_days = {
    bronze      = 14  # Shorter in dev
    silver      = 14
    gold        = 30
    checkpoints = 7
  }
}

module "databricks" {
  source = "../../modules/databricks-workspace"

  env                   = local.env
  aws_region            = var.aws_region
  project_name          = "data-platform-iac"
  databricks_account_id = var.databricks_account_id
  vpc_id                = module.networking.vpc_id
  private_subnet_ids    = module.networking.private_subnet_ids
  security_group_id     = module.networking.databricks_security_group_id
  max_workers           = 2  # Dev: small clusters
  tags                  = local.common_tags

  providers = {
    databricks.mws       = databricks.mws
    databricks.workspace = databricks.workspace
  }
}

module "security" {
  source = "../../modules/security"

  env                      = local.env
  project_name             = "data-platform-iac"
  enable_cloudwatch_alarms = false  # Off in dev
  tags                     = local.common_tags
}
