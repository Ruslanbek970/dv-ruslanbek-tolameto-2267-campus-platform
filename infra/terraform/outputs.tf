output "ingress_ip" {
  description = "Public Elastic IP of the ingress node"
  value       = aws_eip.server.public_ip
}

output "app_url" {
  description = "Production URL"
  value       = "http://${aws_eip.server.public_ip}/"
}

output "grafana_url" {
  description = "Grafana URL"
  value       = "http://${aws_eip.server.public_ip}/grafana/"
}

output "vpc_id" {
  value = aws_vpc.main.id
}

output "vpc_cidr" {
  value = aws_vpc.main.cidr_block
}

output "subnets" {
  description = "Public and private subnet CIDRs"
  value = {
    public  = aws_subnet.public.cidr_block
    private = aws_subnet.private.cidr_block
  }
}

output "server_instance_id" {
  value = aws_instance.server.id
}

output "agent_instance_id" {
  value = aws_instance.agent.id
}

output "agent_private_ip" {
  value = aws_instance.agent.private_ip
}

output "ecr_app_url" {
  value = aws_ecr_repository.app.repository_url
}

output "ecr_ops_url" {
  value = aws_ecr_repository.ops.repository_url
}

output "backup_bucket" {
  value = aws_cloudformation_stack.buckets.outputs["BackupBucket"]
}

output "files_bucket" {
  value = aws_cloudformation_stack.buckets.outputs["FilesBucket"]
}

output "secret_names" {
  value = [for s in aws_secretsmanager_secret.app : s.name]
}
