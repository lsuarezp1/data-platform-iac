output "vpc_id"        { value = module.networking.vpc_id }
output "workspace_url" { value = module.databricks.workspace_url }
output "nat_gateway_ip" { value = module.networking.nat_gateway_public_ip }
