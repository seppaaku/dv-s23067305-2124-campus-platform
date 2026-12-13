terraform {
  required_version = ">= 1.10.0" # S3 native locking (use_lockfile)

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Partial configuration: bucket/key/region come from backend.hcl, which
  # infra/bootstrap-state.sh writes (see backend.hcl.example). State never
  # lives in git. Locking uses an S3 lock file, no DynamoDB table needed.
  backend "s3" {
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = var.prefix
      Owner     = var.owner
      ManagedBy = "terraform"
      Course    = "CSS4003"
    }
  }
}
