# Least privilege: only 80/443 on the ingress node are open to the internet.
# No SSH at all: nodes are managed through SSM Session Manager / Run Command.

resource "aws_security_group" "server" {
  name        = "${var.prefix}-sg-server"
  description = "k3s server: public HTTP/HTTPS ingress only"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${var.prefix}-sg-server" }
}

resource "aws_security_group" "agent" {
  name        = "${var.prefix}-sg-agent"
  description = "k3s agent in the private subnet: cluster traffic only"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${var.prefix}-sg-agent" }
}

resource "aws_vpc_security_group_ingress_rule" "http" {
  security_group_id = aws_security_group.server.id
  description       = "HTTP to Traefik ingress"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_ingress_rule" "https" {
  security_group_id = aws_security_group.server.id
  description       = "HTTPS to Traefik ingress"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

# k3s node-to-node traffic (API 6443, kubelet 10250, flannel VXLAN 8472/udp, metrics)
resource "aws_vpc_security_group_ingress_rule" "server_from_agent" {
  security_group_id            = aws_security_group.server.id
  description                  = "cluster traffic from the agent node"
  referenced_security_group_id = aws_security_group.agent.id
  ip_protocol                  = "-1"
}

resource "aws_vpc_security_group_ingress_rule" "agent_from_server" {
  security_group_id            = aws_security_group.agent.id
  description                  = "cluster traffic from the server node"
  referenced_security_group_id = aws_security_group.server.id
  ip_protocol                  = "-1"
}

resource "aws_vpc_security_group_ingress_rule" "server_self" {
  security_group_id            = aws_security_group.server.id
  description                  = "cluster traffic between server nodes"
  referenced_security_group_id = aws_security_group.server.id
  ip_protocol                  = "-1"
}

resource "aws_vpc_security_group_ingress_rule" "agent_self" {
  security_group_id            = aws_security_group.agent.id
  description                  = "cluster traffic between agent nodes"
  referenced_security_group_id = aws_security_group.agent.id
  ip_protocol                  = "-1"
}

# Egress: nodes pull images/charts and call AWS APIs (ECR, S3, Secrets Manager, SSM)
resource "aws_vpc_security_group_egress_rule" "server_all" {
  security_group_id = aws_security_group.server.id
  description       = "outbound to the internet (images, AWS APIs)"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_vpc_security_group_egress_rule" "agent_all" {
  security_group_id = aws_security_group.agent.id
  description       = "outbound through the NAT instance (images, AWS APIs)"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
