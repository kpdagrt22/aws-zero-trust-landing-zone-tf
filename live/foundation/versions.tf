terraform {
  required_version = ">= 1.10.0"

  backend "s3" {
    key = "state/foundation/terraform.tfstate"
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "aws-zero-trust-landing-zone-tf"
      Environment = "foundation"
      Ephemeral   = "false"
      ManagedBy   = "terraform"
      CostCenter  = "portfolio-lab"
    }
  }
}
