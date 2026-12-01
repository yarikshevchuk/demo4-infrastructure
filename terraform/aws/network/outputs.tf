output "vpc_id" {
  value = aws_vpc.main.id
}

output "vpc_cidr" {
  value = aws_vpc.main.cidr_block
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  value = aws_subnet.private[*].id
}

output "private_subnets" {
  value  = aws_subnet.private[*].cidr_block
}

output "nat_public_ips" {
  value = aws_eip.nat[*].public_ip
}

output "vpn_gateway_id" {
  value = aws_vpn_gateway.main.id
}