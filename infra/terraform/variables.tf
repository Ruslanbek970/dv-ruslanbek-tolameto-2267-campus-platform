variable "prefix" {
  description = "Variant resource_prefix: every cloud and Kubernetes resource name starts with it"
  type        = string
  default     = "dv-ruslanbek-tolameto-2267"
}

variable "region" {
  description = "AWS region (Learner Lab only allows us-east-1)"
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "Variant vpc_cidr"
  type        = string
  default     = "10.135.0.0/16"
}

variable "public_subnet_cidr" {
  description = "Public subnet: k3s server (ingress + NAT instance)"
  type        = string
  default     = "10.135.1.0/24"
}

variable "private_subnet_cidr" {
  description = "Private subnet: k3s agent with PostgreSQL and the stateful workloads"
  type        = string
  default     = "10.135.11.0/24"
}

variable "server_instance_type" {
  description = "k3s server (control plane + ingress + CI runner)"
  type        = string
  default     = "t3.medium"
}

variable "agent_instance_type" {
  description = "k3s agent (database, monitoring, logging)"
  type        = string
  default     = "t3.large"
}

variable "k3s_version" {
  description = "Pinned k3s release"
  type        = string
  default     = "v1.33.5+k3s1"
}

variable "instance_profile_name" {
  description = "Learner Lab cannot create IAM roles, so the nodes use the existing LabInstanceProfile"
  type        = string
  default     = "LabInstanceProfile"
}

variable "repo_url" {
  description = "Public git repository the nodes clone to bootstrap the cluster"
  type        = string
  default     = "https://github.com/Ruslanbek970/dv-ruslanbek-tolameto-2267-campus-platform.git"
}

variable "backup_retention_days" {
  description = "Variant backup_retention_days: lifecycle expiry on the backup bucket"
  type        = number
  default     = 14
}
