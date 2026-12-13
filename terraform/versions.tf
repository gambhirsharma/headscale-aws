terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Recommended: keep state in S3. Terraform >= 1.10 can lock with a
  # lockfile in the bucket itself, so no DynamoDB table is needed.
  #
  # backend "s3" {
  #   bucket       = "my-terraform-state-bucket"
  #   key          = "headscale/terraform.tfstate"
  #   region       = "eu-central-1"
  #   encrypt      = true
  #   use_lockfile = true
  # }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = var.name
      ManagedBy = "terraform"
    }
  }
}
