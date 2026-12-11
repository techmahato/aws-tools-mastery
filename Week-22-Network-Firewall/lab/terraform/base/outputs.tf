output "vpc_id" {
  value = aws_vpc.lab.id
}

output "vpc_cidr" {
  value = aws_vpc.lab.cidr_block
}

output "firewall_subnet_ids" {
  description = "Subnets for the firewall endpoints, in AZ order"
  value       = aws_subnet.firewall[*].id
}

output "protected_subnet_ids" {
  value = aws_subnet.protected[*].id
}

output "test_instance_ids" {
  description = "Connect with: aws ssm start-session --target <id>"
  value       = aws_instance.test[*].id
}

output "routing_mode" {
  value = local.use_firewall ? "THROUGH FIREWALL ${join(",", local.endpoint_ids)}" : "DIRECT TO INTERNET GATEWAY (no firewall)"
}

output "igw_id" {
  value = aws_internet_gateway.igw.id
}

output "protected_route_table_ids" {
  description = "One per AZ (Module 15 break-and-fix uses these)"
  value       = aws_route_table.protected[*].id
}

output "igw_edge_route_table_id" {
  value = aws_route_table.igw_edge.id
}
