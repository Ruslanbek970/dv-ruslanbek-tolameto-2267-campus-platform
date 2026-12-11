data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

data "aws_iam_instance_profile" "lab" {
  name = var.instance_profile_name
}

locals {
  common_user_data = {
    prefix      = var.prefix
    region      = var.region
    k3s_version = var.k3s_version
    token_id    = aws_secretsmanager_secret.k3s_token.name
  }
}

resource "aws_instance" "server" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.server_instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.server.id]
  iam_instance_profile   = data.aws_iam_instance_profile.lab.name
  source_dest_check      = false # NAT instance for the private subnet
  # no key pair: no SSH, access only through SSM

  user_data = templatefile("${path.module}/templates/k3s-server.sh.tftpl", merge(local.common_user_data, {
    repo_url     = var.repo_url
    private_cidr = var.private_subnet_cidr
  }))
  user_data_replace_on_change = true

  metadata_options {
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 2          # pods (ESO, app, backups) use the node role
  }

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "${var.prefix}-k3s-server", Role = "k3s-server" }

  depends_on = [aws_secretsmanager_secret_version.k3s_token, aws_internet_gateway.main]
}

resource "aws_eip" "server" {
  domain   = "vpc"
  instance = aws_instance.server.id
  tags     = { Name = "${var.prefix}-ingress-eip" }
}

resource "aws_instance" "agent" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.agent_instance_type
  subnet_id              = aws_subnet.private.id
  vpc_security_group_ids = [aws_security_group.agent.id]
  iam_instance_profile   = data.aws_iam_instance_profile.lab.name

  user_data = templatefile("${path.module}/templates/k3s-agent.sh.tftpl", merge(local.common_user_data, {
    server_ip = aws_instance.server.private_ip
  }))
  user_data_replace_on_change = true

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  root_block_device {
    volume_size = 40
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "${var.prefix}-k3s-agent", Role = "k3s-agent" }

  depends_on = [aws_route_table_association.private, aws_eip.server]
}
