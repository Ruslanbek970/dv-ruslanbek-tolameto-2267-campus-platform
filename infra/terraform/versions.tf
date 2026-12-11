terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
  }

  # Remote state in S3 (never in git). The bucket is created once by ops/tf-backend.sh.
  backend "s3" {
    bucket       = "dv-ruslanbek-tolameto-2267-tfstate"
    key          = "campus-platform/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project = var.prefix
      Owner   = "Ruslanbek Tolametov"
      Managed = "terraform"
    }
  }
}
