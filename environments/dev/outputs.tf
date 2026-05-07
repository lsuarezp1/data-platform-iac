output "vpc_id"           { value = module.networking.vpc_id }
output "workspace_url"    { value = module.databricks.workspace_url }
output "nat_gateway_ip"   { value = module.networking.nat_gateway_public_ip }
output "bronze_bucket"    { value = module.s3_delta_lake.bucket_names["bronze"] }
output "silver_bucket"    { value = module.s3_delta_lake.bucket_names["silver"] }
output "gold_bucket"      { value = module.s3_delta_lake.bucket_names["gold"] }
output "access_analyzer"  { value = module.security.access_analyzer_arn }
