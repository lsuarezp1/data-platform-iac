# data-platform-iac

[![Terraform Plan](https://github.com/lsuarezp1/data-platform-iac/actions/workflows/terraform-plan.yml/badge.svg)](https://github.com/lsuarezp1/data-platform-iac/actions/workflows/terraform-plan.yml)
[![Terraform Apply](https://github.com/lsuarezp1/data-platform-iac/actions/workflows/terraform-apply.yml/badge.svg)](https://github.com/lsuarezp1/data-platform-iac/actions/workflows/terraform-apply.yml)

> Infrastructure-as-Code portfolio project provisioning three isolated AWS environments (Dev / QA / Prod) with Databricks workspaces and S3 Delta Lake storage using Terraform and GitHub Actions. Zero/low-cost design.

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────┐
│  AWS Account                                            │
│                                                         │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐   │
│  │  Dev VPC     │  │  QA VPC      │  │  Prod VPC    │   │
│  │ 10.10.0.0/16 │  │ 10.20.0.0/16 │  │ 10.30.0.0/16 │   │
│  │              │  │              │  │              │   │
│  │ Databricks   │  │ Databricks   │  │ Databricks   │   │
│  │ Workspace    │  │ Workspace    │  │ Workspace    │   │
│  └──────────────┘  └──────────────┘  └──────────────┘   │
│                                                         │
│  S3 Delta Lake (medallion per environment)              │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌────────┐   │
│  │  Bronze  │→ │  Silver  │→ │   Gold   │  │ Chkpts │   │
│  │ (raw)    │  │ (cleaned)│  │(business)│  │        │   │
│  └──────────┘  └──────────┘  └──────────┘  └────────┘   │
│                                                         │
│  Remote State: S3 bucket + DynamoDB lock table          │
└─────────────────────────────────────────────────────────┘
```

## AWS Solutions Architect Topics Covered

| Domain | Topics |
|--------|--------|
| **Secure Architecture** | IAM roles/policies, instance profiles, S3 BPA, bucket policies (HTTPS-only, VPC endpoint conditions), Security Groups, NACLs, VPC endpoints, IAM Access Analyzer, cross-account roles with external ID |
| **Resilient Architecture** | S3 versioning, lifecycle policies, DynamoDB PITR, multi-AZ subnets, remote state locking |
| **High Performance** | VPC Gateway Endpoints (S3+DynamoDB FREE), S3 Intelligent-Tiering, DynamoDB on-demand, Databricks cluster auto-termination |
| **Cost Optimization** | S3 Standard→IA→Glacier lifecycle, PAY_PER_REQUEST DynamoDB, single NAT GW, worker caps, EC2 Spot instances |

See [`docs/exam-topics-coverage.md`](docs/exam-topics-coverage.md) for the complete mapping.

## Prerequisites

- Terraform >= 1.6.0
- AWS CLI configured (`aws configure`)
- Databricks account (E2/MWS)
- GitHub repository with secrets configured (see below)

## Quick Start

```bash
# 1. Bootstrap remote state (run once)
make bootstrap-init
make bootstrap-apply

# 2. Update backend.tf files with your account ID
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
sed -i "s/REPLACE_WITH_ACCOUNT_ID/$ACCOUNT_ID/g" environments/*/backend.tf

# 3. Deploy dev
make plan ENV=dev
make apply ENV=dev

# 4. Deploy qa and prod
make apply ENV=qa
make apply ENV=prod
```

## Module Structure

```
.
├── bootstrap/                  # Remote state (S3 + DynamoDB) — run once
├── modules/
│   ├── networking/             # VPC, subnets, NACLs, NAT GW, VPC endpoints, flow logs
│   ├── s3-delta-lake/          # Medallion buckets, lifecycle, IAM, SSM params
│   ├── databricks-workspace/   # E2 workspace, cross-account role, cluster policy
│   └── security/               # IAM Access Analyzer, password policy, CloudWatch alarms
├── environments/
│   ├── dev/                    # CIDR: 10.10.0.0/16, short retention, no alarms
│   ├── qa/                     # CIDR: 10.20.0.0/16, medium retention, alarms on
│   └── prod/                   # CIDR: 10.30.0.0/16, long retention, all controls on
├── .github/workflows/
│   ├── terraform-plan.yml      # Plan on PR — posts diff as comment
│   ├── terraform-apply.yml     # Apply on merge: dev→qa→prod (prod needs approval)
│   └── terraform-destroy.yml   # Manual destroy (workflow_dispatch only)
└── docs/
    ├── exam-topics-coverage.md
    └── omitted-best-practices-cost-table.md  ← ⭐ Study this for the exam
```

## Environment Differences

| Config | Dev | QA | Prod |
|--------|-----|----|------|
| VPC CIDR | 10.10.0.0/16 | 10.20.0.0/16 | 10.30.0.0/16 |
| Max Databricks workers | 2 | 4 | 8 |
| Bronze retention | 14 days | 30 days | 90 days |
| Gold retention | 30 days | 60 days | 365 days |
| Flow log retention | 14 days | 30 days | 90 days |
| CloudWatch alarms | ❌ | ✅ | ✅ |
| `force_destroy` on S3 | `true` | `true` | `false` |
| Prod approval gate | — | — | ✅ (GitHub Environments) |

## GitHub Actions Setup

### Required Secrets

| Secret | Description |
|--------|-------------|
| `AWS_PLAN_ROLE_ARN` | IAM role ARN for `terraform plan` (read-only) |
| `AWS_APPLY_ROLE_ARN` | IAM role ARN for `terraform apply` (read-write) |
| `DATABRICKS_ACCOUNT_ID` | Databricks account UUID |
| `DATABRICKS_CLIENT_ID` | Databricks service principal client ID |
| `DATABRICKS_CLIENT_SECRET` | Databricks service principal client secret |

### OIDC Setup (no long-lived AWS keys)

```bash
# Create OIDC provider for GitHub Actions
aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1

# Create IAM role trusting GitHub OIDC (adjust repo + branch as needed)
# See: https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/configuring-openid-connect-in-amazon-web-services
```

### Branch Strategy

```
feature/* → PR → main
PR:   plan workflow runs, posts diff comment per changed environment
Merge: apply workflow runs — dev (auto) → qa (auto) → prod (manual approval)
```

## Cost Estimate

| Resource | Cost |
|----------|------|
| NAT Gateway | ~$32/month |
| S3 (state + flow logs + medallion) | ~$1–5/month |
| DynamoDB (PAY_PER_REQUEST) | ~$0.01/month |
| VPC, Subnets, Route Tables | Free |
| S3 + DynamoDB VPC Endpoints | Free |
| IAM Access Analyzer | Free |
| SSM Parameter Store (Standard) | Free |
| Databricks workspace (no running clusters) | Free |
| **Total (no clusters running)** | **~$33–40/month** |
| **With clusters active** | +Databricks DBU + EC2 costs |

> Destroy unused environments to eliminate NAT GW cost: `make destroy ENV=dev`

## Best Practices Omitted (Cost Reasons)

See [`docs/omitted-best-practices-cost-table.md`](docs/omitted-best-practices-cost-table.md) for a comprehensive table covering 30+ AWS best practices that were intentionally deferred due to cost, and why each one matters for production workloads and the AWS Solutions Architect exam.

---

*Built by [@lsuarezp1](https://github.com/lsuarezp1)*
