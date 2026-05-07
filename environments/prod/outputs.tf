output "vpc_id"        { value = module.networking.vpc_id }
output "workspace_url" { value = module.databricks.workspace_url }
output "nat_gateway_ip" { value = module.networking.nat_gateway_public_ip }
output "gold_bucket"   { value = module.s3_delta_lake.bucket_names["gold"] }
