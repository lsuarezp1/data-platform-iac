# Best Practices Omitted Due to AWS Cost — Reference Guide

> **Purpose:** Every service below is the AWS-recommended "gold standard" for this architecture.
> Each was intentionally excluded to keep this portfolio project at **zero/near-zero cost**.
> Understanding *why* each one exists is high-value for the AWS Solutions Architect exam.

---

## 🔐 Security & Compliance

| Service / Feature | Why It's Best Practice | Why We Skipped | Exam Domain | Est. Cost |
|---|---|---|---|---|
| **AWS KMS Customer Managed Key (CMK)** | Granular key rotation, cross-account sharing, full audit of every encryption event via CloudTrail. Required by compliance frameworks (HIPAA, PCI-DSS). | We use SSE-S3 (AES256, AWS-managed). CMK adds $1/key/month + $0.03/10K API calls. | Security | ~$1–5/mo per key |
| **AWS CloudTrail (Data Events)** | Logs every S3 GetObject/PutObject and Lambda invocation. Essential for forensic audit, compliance, and incident response. | Management events have 90-day free history. Data events (S3 object-level) cost $0.10/100K events — expensive on active data lakes. | Security | $0.10/100K events |
| **AWS Config** | Continuously evaluates resource configurations against rules (e.g., "S3 must be encrypted," "SGs must not allow 0.0.0.0/0"). Automatic compliance drift detection. | $0.003 per config item recorded + $1–5/rule/month. Config + rules add up fast across 3 environments. | Security | ~$10–30/mo |
| **Amazon GuardDuty** | ML-based threat detection: detects compromised credentials, crypto-mining, unusual API calls, exfiltration patterns. | First 30 days free, then $0.002–$4/GB of logs analyzed. Reads CloudTrail, VPC Flow Logs, DNS logs. | Security | ~$5–20/mo |
| **AWS Security Hub** | Aggregates findings from GuardDuty, Config, Inspector, Macie. Single-pane security posture dashboard with CIS benchmark scores. | Requires GuardDuty + Config to be meaningful. $0.001 per security check/account/region. | Security | ~$5–15/mo |
| **Amazon Macie** | Discovers and classifies sensitive data (PII, credentials, financial data) in S3 buckets using ML. | $1/GB for data classified + $0.10/bucket/month. Critical for regulated data but expensive on a Delta Lake. | Security | ~$5–50/mo |
| **Amazon Inspector** | Automated vulnerability assessment for EC2 instances and container images (Databricks clusters run on EC2). | $0.111/instance/month (EC2) + $0.09/container image. Valuable for production but adds up with ephemeral Databricks VMs. | Security | ~$5–20/mo |
| **AWS Organizations + SCPs** | Enforce guardrails across multiple AWS accounts (e.g., deny creation of public S3 buckets, restrict regions). True multi-account isolation. | Requires separate AWS accounts per env (dev/qa/prod). Organizations is free but managing 3+ accounts adds operational complexity. This project uses 1 account with logical isolation. | Security | Free, but complexity cost |
| **AWS IAM Identity Center (SSO)** | Centralized SSO for console + CLI access. No long-lived IAM user access keys. Best practice for human access. | Requires AWS Organizations. Free, but org setup adds scope beyond this project. | Security, IAM | Free |
| **AWS Secrets Manager** | Stores, rotates, and audits secrets (DB passwords, API keys). Auto-rotation capability. | $0.40/secret/month + $0.05/10K API calls. We use SSM Parameter Store (Standard = free) for non-rotating secrets. | Security | $0.40/secret/mo |
| **VPC Interface Endpoints (PrivateLink)** | Keep all AWS API traffic inside the AWS backbone — never touching the internet. Endpoints for SSM, KMS, STS, ECR, etc. | Gateway endpoints (S3, DynamoDB) are **free** — we use those. Interface endpoints (all other services) cost $0.01/AZ/hour = ~$7.20/endpoint/month/AZ. | Networking | $7.20/endpoint/AZ/mo |
| **AWS Detective** | Investigates security findings from GuardDuty using ML-powered graph analysis. Root-cause security incidents. | Requires GuardDuty. $2–5/GB ingested. Not justified without active threat detection. | Security | ~$5–20/mo |

---

## 🌐 High Availability & Resilience

| Service / Feature | Why It's Best Practice | Why We Skipped | Exam Domain | Est. Cost |
|---|---|---|---|---|
| **Multi-AZ NAT Gateways** | One NAT GW per AZ eliminates single point of failure for private subnet egress. Required for 99.99% SLA. | Each NAT GW costs $0.045/hour = ~$32/month. We use 1 NAT GW — AZ failure would disrupt all private traffic. | HA / Resilience | +$32/mo per extra AZ |
| **AWS Backup** | Centralized, policy-driven backup for S3, DynamoDB, EBS, RDS. Supports cross-region and cross-account copies. | $0.05/GB/month + restore costs. DynamoDB PITR (which we DO enable) covers the most important recovery scenario. | HA / DR | ~$0.05/GB/mo |
| **S3 Cross-Region Replication (CRR)** | Asynchronously replicate S3 objects to a bucket in another region for DR. Required for RTO/RPO compliance in regulated industries. | Replication charges per GB + storage in second region doubles costs. We use S3 versioning + lifecycle for recovery within the primary region. | HA / DR | +100% storage cost |
| **DynamoDB Global Tables** | Multi-region, active-active DynamoDB replication for the state lock table. Sub-second replication. | Our DynamoDB table is only a Terraform lock table — a region failure just means you can't run Terraform, not a data loss event. | HA / DR | 2x DynamoDB cost |
| **Multi-Region Active-Active Architecture** | Route 53 + ALB + resources in ≥2 regions for zero-RPO failover. | Doubles entire infrastructure cost. This is a portfolio project, not a production SLA commitment. | HA / DR | 2x all costs |

---

## 📊 Observability & Operations

| Service / Feature | Why It's Best Practice | Why We Skipped | Exam Domain | Est. Cost |
|---|---|---|---|---|
| **AWS CloudTrail (enabled account-wide)** | Full audit log of all AWS API calls. Required for SOC2, ISO 27001, HIPAA. Free for 1 management trail but S3 storage adds up. | We reference it conceptually and build alarms against it, but don't provision it in the module to avoid mandatory S3 storage costs. | Monitoring | ~$2–5/mo S3 storage |
| **Amazon CloudWatch Logs Insights** | Ad-hoc log querying across Lambda, ECS, EC2, custom app logs. Powerful for debugging. | $0.005/GB ingested + $0.005/GB scanned. We only provision CloudWatch Alarms (partial free tier). | Monitoring | $0.005/GB |
| **AWS X-Ray** | Distributed tracing for application requests across services. Visualizes latency, errors, and downstream dependencies. | $5/million traces recorded. No application code in this repo to instrument. | Monitoring | $5/M traces |
| **Amazon OpenSearch Service (formerly Elasticsearch)** | Centralized log analytics + Kibana dashboards for VPC flow logs, CloudTrail, and application logs. | Minimum ~$20–50/month for the smallest OpenSearch instance. Flow logs go to S3 and can be queried with Athena instead (pay-per-query). | Monitoring | ~$20–50/mo |
| **AWS Health Dashboard / EventBridge Health Events** | Automated notifications for AWS service health events affecting your resources. | EventBridge is mostly free at low volume, but wiring Health events + SNS topics + Lambda adds complexity with minimal portfolio demo value. | Monitoring | Minimal |

---

## 🚀 Data & Compute

| Service / Feature | Why It's Best Practice | Why We Skipped | Exam Domain | Est. Cost |
|---|---|---|---|---|
| **Databricks Unity Catalog** | Enterprise-grade data governance: column-level security, data lineage, audit logs, cross-workspace access. | Requires a Databricks Unity Catalog metastore (free) but adds significant setup complexity and requires AAD/OAuth integration. | Data Governance | Free tier available |
| **AWS Glue Data Catalog** | Central metadata repository for all data assets. Hive-compatible, integrated with Athena, EMR, Redshift. | $1/100K objects stored/month. Useful for making Delta tables queryable from Athena, but adds cost + Glue Crawler setup. | Data Integration | $1/100K objects |
| **Amazon Athena** | Serverless SQL on S3 (Delta Lake via connectors). Pay-per-query for ad-hoc analysis. | $5/TB scanned. With Delta format and partitioning, costs are manageable, but we don't add it to keep scope tight. Good next step for the portfolio! | Analytics | $5/TB scanned |
| **Databricks Delta Sharing** | Open protocol for sharing Delta tables across organizations without data copying. | Requires Unity Catalog. Portfolio enhancement, not core IaC. | Data Sharing | Free protocol |
| **AWS Transfer Family (SFTP/FTPS)** | Managed file transfer into S3. Replaces legacy FTP servers for ingesting partner data to the bronze layer. | $0.30/hour ($216/month) regardless of usage. Expensive for a portfolio. | Data Ingestion | ~$216/mo |
| **Amazon MSK (Managed Kafka)** | Fully managed Kafka for real-time streaming into the bronze layer. Best practice for event-driven architectures. | Minimum ~$50–200/month for the smallest MSK cluster (3 brokers). | Real-time Ingestion | ~$200+/mo |
| **AWS DMS (Database Migration Service)** | Continuously replicate database changes (CDC) into the bronze layer. | $0.018/hour for replication instance. Relevant for CDC patterns but no source DB in this project. | Data Migration | ~$13/mo |

---

## 🏗️ Infrastructure & Governance

| Service / Feature | Why It's Best Practice | Why We Skipped | Exam Domain | Est. Cost |
|---|---|---|---|---|
| **AWS Transit Gateway** | Hub-and-spoke network topology connecting multiple VPCs (dev/qa/prod) and on-premises. Required for cross-VPC communication in multi-account. | $0.05/hour + $0.02/GB processed = ~$36/month base. We use completely isolated VPCs with no cross-VPC traffic requirement. | Networking | ~$36/mo base |
| **AWS WAF (Web Application Firewall)** | Layer 7 protection: SQL injection, XSS, bad bots, rate limiting for any public-facing endpoints. | $5/web ACL/month + $1/million requests. No public-facing endpoints in this architecture. | Security | $5/ACL/mo |
| **AWS Shield Advanced** | DDoS protection with 24/7 DRT (DDoS Response Team) access and attack cost protection. | $3,000/month flat fee. Shield Standard (free) is sufficient for portfolio use. | Security | $3,000/mo |
| **AWS Direct Connect** | Dedicated private network connection from on-premises to AWS. Consistent bandwidth, reduced latency vs internet. | $0.025–$0.30/hour for the connection + port fees. No on-premises connectivity needed. | Networking | $200+/mo |
| **AWS Service Control Policies (SCPs)** | Guardrails that apply to all accounts in an AWS Organization. Can't be overridden by account admins. | Requires AWS Organizations. We use IAM policies and bucket policies for the same outcome within a single account. | Governance | Free, org required |
| **AWS Control Tower** | Automated multi-account AWS environment setup with landing zones, guardrails, and SSO. | Requires AWS Organizations + multiple accounts. Excellent for enterprise, overkill for a single-account portfolio. | Governance | Free service, infra cost |
| **Terraform Cloud / HCP Terraform** | Remote execution, state management with fine-grained access, cost estimation, policy checks (Sentinel). | We use S3 + DynamoDB which achieves the same state management goal at zero cost vs $20/user/month for Terraform Cloud Teams. | IaC | $20/user/mo |
| **Amazon ECR (private) + CodeBuild** | Store custom Spark/DBT container images in ECR, built via CodeBuild CI/CD. | $0.10/GB/month ECR storage + CodeBuild compute time. No custom containers in this project. | CI/CD | $0.10/GB/mo |

---

## 📋 Summary Scorecard

| Category | Services Used (Zero/Low Cost) | Best Practices Deferred (Cost Reason) |
|---|---|---|
| **Security** | IAM, Security Groups, NACLs, S3 BPA, SSE-S3, IAM Access Analyzer, SSM | KMS CMK, GuardDuty, Config, Macie, Inspector, Security Hub, Secrets Manager |
| **Networking** | VPC, Subnets, IGW, NAT GW (×1), Flow Logs→S3, VPC Gateway Endpoints | Multi-AZ NAT, Interface Endpoints (PrivateLink), Transit Gateway, WAF |
| **Storage** | S3 Versioning, Lifecycle (IA→Glacier), HTTPS-only policies, Access Logging | CRR, KMS CMK, Intelligent-Tiering (added!), Macie scanning |
| **Observability** | VPC Flow Logs, CloudWatch Alarms, SNS, DynamoDB PITR | CloudTrail Data Events, X-Ray, OpenSearch, CloudWatch Insights |
| **HA / Resilience** | DynamoDB PITR, S3 Versioning, Multi-AZ Subnets | Multi-AZ NAT, AWS Backup, CRR, Multi-Region Active-Active |
| **Governance** | IAM least-privilege, IAM Password Policy, GitHub Environments approval gates | AWS Organizations, SCPs, Control Tower, SSO, Terraform Cloud |
| **Data Platform** | Delta Lake medallion, Databricks cluster policies (auto-termination) | Unity Catalog, Glue, Athena, MSK, DMS |

---

*This table is intentionally thorough for use as an AWS Solutions Architect exam study aid.*  
*All cost estimates are approximate (us-east-1, May 2026).*
