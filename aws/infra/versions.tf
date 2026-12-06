terraform {
  required_version = ">= 1.6"
  required_providers {
    aws     = { source = "hashicorp/aws", version = "~> 6.10" }
    archive = { source = "hashicorp/archive", version = "~> 2.7" }
  }
}

# use_floci = true points every service at the local Floci emulator with dummy credentials.
provider "aws" {
  region                      = var.region
  access_key                  = var.use_floci ? "test" : null
  secret_key                  = var.use_floci ? "test" : null
  skip_credentials_validation = var.use_floci
  skip_requesting_account_id  = var.use_floci
  skip_metadata_api_check     = var.use_floci
  s3_use_path_style           = var.use_floci

  # Only services this stack uses. Budgets are skipped on Floci (see budget.tf).
  endpoints {
    bedrockagent     = local.ep # Floci gap: not implemented, KB resources are skipped on Floci
    bedrockagentcore = local.ep
    cloudwatchlogs   = local.ep
    ecr              = local.ep
    iam              = local.ep
    kms              = local.ep
    lambda           = local.ep
    s3               = local.ep
    s3vectors        = local.ep
    sns              = local.ep
    sts              = local.ep
  }

  default_tags {
    tags = { project = "aws-ops-copilot", env = "lab" }
  }
}

locals {
  ep = var.use_floci ? var.floci_endpoint : null
}
