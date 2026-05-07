# AWS Solutions Architect Exam — Topics Coverage Map

> All topics below are directly implemented in this repository's Terraform code.

## Domain 1: Design Secure Architectures

| Topic | Where Implemented | File |
|---|---|---|
| IAM Roles & Policies (least privilege) | Databricks cross-account role, S3 IAM role | `modules/s3-delta-lake/main.tf`, `modules/databricks-workspace/main.tf` |
| IAM Instance Profiles | EC2 → S3 access for Databricks clusters | `modules/s3-delta-lake/main.tf` |
| S3 Block Public Access | All buckets in all modules | All `main.tf` files |
| S3 Bucket Policies (HTTPS-only, VPC endpoint condition) | Medallion bucket policies | `modules/s3-delta-lake/main.tf` |
| Encryption at rest (SSE-S3 AES256) | All S3 buckets, DynamoDB | All modules |
| Encryption in transit (HTTPS-only bucket policy) | S3 bucket policies | `modules/s3-delta-lake/main.tf`, `bootstrap/main.tf` |
| Security Groups (stateful, instance-level) | Databricks SG | `modules/networking/main.tf` |
| Network ACLs (stateless, subnet-level) | Private + public NACLs | `modules/networking/main.tf` |
| VPC Endpoint Policies | S3 gateway endpoint policy | `modules/networking/main.tf` |
| IAM Access Analyzer | Account-scope analyzer | `modules/security/main.tf` |
| IAM Password Policy | Account-wide password rules | `modules/security/main.tf` |
| Cross-account IAM roles + External ID | Databricks control plane trust | `modules/databricks-workspace/main.tf` |
| SNS for security alerting | Security alerts topic | `modules/security/main.tf` |
| CloudWatch Alarms | Root account usage alarm | `modules/security/main.tf` |

## Domain 2: Design Resilient Architectures

| Topic | Where Implemented | File |
|---|---|---|
| S3 Versioning | All medallion + state buckets | All modules |
| S3 Lifecycle Policies (Standard-IA → Glacier IR) | All S3 buckets | All modules |
| DynamoDB Point-in-Time Recovery (PITR) | State lock table | `bootstrap/main.tf` |
| DynamoDB PAY_PER_REQUEST billing | State lock table | `bootstrap/main.tf` |
| Multi-AZ Subnets (2 AZs) | Public + private subnets across 2 AZs | `modules/networking/main.tf` |
| NAT Gateway (single, cost trade-off documented) | Private subnet egress | `modules/networking/main.tf` |
| S3 remote state (prevents state conflicts) | Backend | `bootstrap/main.tf`, `*/backend.tf` |

## Domain 3: Design High-Performing Architectures

| Topic | Where Implemented | File |
|---|---|---|
| VPC Gateway Endpoints (S3 + DynamoDB) | Keep traffic on AWS backbone, free | `modules/networking/main.tf` |
| S3 Intelligent-Tiering transition | Lifecycle rules on medallion buckets | `modules/s3-delta-lake/main.tf` |
| DynamoDB on-demand capacity | No capacity planning needed | `bootstrap/main.tf` |
| Databricks cluster auto-termination | Cluster policy 30-min timeout | `modules/databricks-workspace/main.tf` |
| SPOT_WITH_FALLBACK instances | Cluster policy node type | `modules/databricks-workspace/main.tf` |
| S3 Glacier IR for noncurrent versions | Lifecycle transitions | `modules/s3-delta-lake/main.tf` |
| SSM Parameter Store | Fast config lookups without secrets overhead | All modules |

## Domain 4: Design Cost-Optimized Architectures

| Topic | Where Implemented | File |
|---|---|---|
| S3 lifecycle (Standard → IA → Glacier) | Per-layer retention policies | `modules/s3-delta-lake/main.tf` |
| DynamoDB PAY_PER_REQUEST | Only pay per lock operation | `bootstrap/main.tf` |
| Single NAT Gateway (cost vs HA trade-off) | Documented trade-off | `modules/networking/main.tf` |
| Databricks worker caps (max_workers variable) | Cluster policy | `modules/databricks-workspace/main.tf` |
| Auto-termination (30 min idle) | Cluster policy | `modules/databricks-workspace/main.tf` |
| EC2 Spot instances (SPOT_WITH_FALLBACK) | Cluster policy | `modules/databricks-workspace/main.tf` |
| Noncurrent version expiration | Avoids unlimited version storage | All S3 modules |
| Environment-specific retention (dev < qa < prod) | tfvars per environment | All `terraform.tfvars` |
| S3 access logging to separate bucket | Avoids logging loop cost | `modules/s3-delta-lake/main.tf` |

## Additional AWS SA Topics

| Topic | Where Implemented |
|---|---|
| VPC CIDR design (non-overlapping: 10.10/16, 10.20/16, 10.30/16) | `terraform.tfvars` per env |
| Public vs Private subnet separation | `modules/networking/main.tf` |
| Internet Gateway (public subnet routing) | `modules/networking/main.tf` |
| Route Table associations | `modules/networking/main.tf` |
| VPC Flow Logs → S3 | `modules/networking/main.tf` |
| S3 Server Access Logging | `modules/s3-delta-lake/main.tf`, `bootstrap/main.tf` |
| Terraform remote state (S3 + DynamoDB) | `bootstrap/main.tf` |
| GitHub Actions OIDC (no long-lived AWS keys) | `.github/workflows/*.yml` |
| Multi-environment promotion (dev→qa→prod) | `.github/workflows/terraform-apply.yml` |
| Manual approval gate (prod) | GitHub Environments in apply workflow |
| Default tags (cost allocation) | Provider `default_tags` in all env `main.tf` |
| S3 `force_destroy = false` for prod | `modules/s3-delta-lake/main.tf` |
| `prevent_destroy` lifecycle on state bucket | `bootstrap/main.tf` |
