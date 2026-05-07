###############################################################################
# MODULE: networking
# Covers: VPC, Subnets (multi-AZ), IGW, NAT GW, Route Tables, Security Groups,
#         NACLs, VPC Gateway Endpoints (S3 + DynamoDB — FREE), VPC Flow Logs
###############################################################################

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

data "aws_availability_zones" "available" {
  state = "available"
}

###############################################################################
# VPC  (Exam topic: VPC fundamentals, CIDR design)
###############################################################################
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true  # Required by Databricks
  enable_dns_hostnames = true  # Required by Databricks

  tags = merge(var.tags, { Name = "${var.env}-vpc" })
}

###############################################################################
# Internet Gateway  (Exam topic: IGW — public internet access for public subnets)
###############################################################################
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  tags   = merge(var.tags, { Name = "${var.env}-igw" })
}

###############################################################################
# Subnets — Public + Private across 2 AZs
# Exam topic: Multi-AZ HA design, public vs private subnet distinction
###############################################################################
resource "aws_subnet" "public" {
  count                   = 2
  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 4, count.index)
  availability_zone       = data.aws_availability_zones.available.names[count.index]
  map_public_ip_on_launch = true # Public subnets assign public IPs

  tags = merge(var.tags, {
    Name = "${var.env}-public-${count.index + 1}"
    Tier = "public"
  })
}

resource "aws_subnet" "private" {
  count             = 2
  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 4, count.index + 4)
  availability_zone = data.aws_availability_zones.available.names[count.index]

  tags = merge(var.tags, {
    Name = "${var.env}-private-${count.index + 1}"
    Tier = "private"
    # Databricks requires these tags for workspace injection
    "kubernetes.io/role/internal-elb" = "1"
  })
}

###############################################################################
# NAT Gateway  (Exam topic: NAT GW for private subnet internet access)
# Cost trade-off: single NAT GW (1 AZ) vs per-AZ HA — see cost table
###############################################################################
resource "aws_eip" "nat" {
  domain     = "vpc"
  depends_on = [aws_internet_gateway.main]
  tags       = merge(var.tags, { Name = "${var.env}-nat-eip" })
}

resource "aws_nat_gateway" "main" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id # Single NAT GW — portfolio cost trade-off
  depends_on    = [aws_internet_gateway.main]
  tags          = merge(var.tags, { Name = "${var.env}-nat-gw" })
}

###############################################################################
# Route Tables  (Exam topic: Route table associations, 0.0.0.0/0 routing)
###############################################################################
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = merge(var.tags, { Name = "${var.env}-public-rt" })
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.main.id
  }

  tags = merge(var.tags, { Name = "${var.env}-private-rt" })
}

resource "aws_route_table_association" "public" {
  count          = 2
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private" {
  count          = 2
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

###############################################################################
# Network ACLs  (Exam topic: NACLs — stateless, subnet-level firewall)
# NACLs are free; provides defense-in-depth layered with Security Groups
###############################################################################
resource "aws_network_acl" "private" {
  vpc_id     = aws_vpc.main.id
  subnet_ids = aws_subnet.private[*].id

  # Inbound: allow all from VPC CIDR only
  ingress {
    rule_no    = 100
    protocol   = "-1"
    action     = "allow"
    cidr_block = var.vpc_cidr
    from_port  = 0
    to_port    = 0
  }

  # Inbound: allow return traffic (ephemeral ports) from internet
  ingress {
    rule_no    = 200
    protocol   = "tcp"
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 1024
    to_port    = 65535
  }

  # Outbound: allow all (NAT GW handles filtering at instance level)
  egress {
    rule_no    = 100
    protocol   = "-1"
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 0
    to_port    = 0
  }

  tags = merge(var.tags, { Name = "${var.env}-private-nacl" })
}

resource "aws_network_acl" "public" {
  vpc_id     = aws_vpc.main.id
  subnet_ids = aws_subnet.public[*].id

  ingress {
    rule_no    = 100
    protocol   = "-1"
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 0
    to_port    = 0
  }

  egress {
    rule_no    = 100
    protocol   = "-1"
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 0
    to_port    = 0
  }

  tags = merge(var.tags, { Name = "${var.env}-public-nacl" })
}

###############################################################################
# Security Group — Databricks workspace
# Exam topic: Security Groups — stateful, instance-level firewall
###############################################################################
resource "aws_security_group" "databricks" {
  name        = "${var.env}-databricks-sg"
  description = "Security group for Databricks workspace nodes"
  vpc_id      = aws_vpc.main.id

  # Databricks requires: all traffic within the SG (cluster node communication)
  ingress {
    description = "All traffic within SG (Databricks cluster comms)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true
  }

  # HTTPS inbound from VPC only (control plane → data plane)
  ingress {
    description = "HTTPS from VPC"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  # Egress: all outbound (required for Databricks to reach AWS services)
  egress {
    description = "All outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, { Name = "${var.env}-databricks-sg" })
}

###############################################################################
# VPC Gateway Endpoints — S3 & DynamoDB  (Exam topic: VPC Endpoints)
# Gateway endpoints are FREE — traffic stays inside AWS backbone, no data transfer fees
###############################################################################
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway" # FREE — no hourly or data-processing charges

  route_table_ids = [
    aws_route_table.private.id,
    aws_route_table.public.id
  ]

  policy = data.aws_iam_policy_document.s3_endpoint_policy.json

  tags = merge(var.tags, { Name = "${var.env}-s3-endpoint" })
}

data "aws_iam_policy_document" "s3_endpoint_policy" {
  # Exam topic: VPC Endpoint Policies — restrict which S3 buckets are accessible
  statement {
    effect    = "Allow"
    actions   = ["s3:*"]
    resources = ["*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalAccount"
      values   = [var.aws_account_id]
    }
  }
}

resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.aws_region}.dynamodb"
  vpc_endpoint_type = "Gateway" # FREE

  route_table_ids = [aws_route_table.private.id]

  tags = merge(var.tags, { Name = "${var.env}-dynamodb-endpoint" })
}

###############################################################################
# VPC Flow Logs  (Exam topic: Flow Logs — network traffic audit, troubleshooting)
# Logs to S3 — small storage cost but high exam relevance
###############################################################################
resource "aws_flow_log" "main" {
  log_destination      = "${aws_s3_bucket.flow_logs.arn}/flow-logs/"
  log_destination_type = "s3"
  traffic_type         = "ALL" # ACCEPT, REJECT, or ALL
  vpc_id               = aws_vpc.main.id

  log_format = "$${version} $${account-id} $${interface-id} $${srcaddr} $${dstaddr} $${srcport} $${dstport} $${protocol} $${packets} $${bytes} $${start} $${end} $${action} $${log-status}"

  tags = merge(var.tags, { Name = "${var.env}-flow-logs" })
}

resource "aws_s3_bucket" "flow_logs" {
  bucket        = "${var.project_name}-${var.env}-flow-logs-${var.aws_account_id}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "flow_logs" {
  bucket                  = aws_s3_bucket.flow_logs.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "flow_logs" {
  bucket = aws_s3_bucket.flow_logs.id
  rule {
    id     = "expire-flow-logs"
    status = "Enabled"
    expiration { days = var.flow_log_retention_days }
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "flow_logs" {
  bucket = aws_s3_bucket.flow_logs.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}
