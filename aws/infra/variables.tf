variable "region" {
  description = "AWS region. The lab is pinned to us-east-1."
  type        = string
  default     = "us-east-1"
}

variable "prefix" {
  description = "Name prefix for every resource."
  type        = string
  default     = "opscopilot"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,20}$", var.prefix))
    error_message = "prefix must be 3-21 chars: lowercase letters, digits, hyphens, starting with a letter."
  }
}

variable "use_floci" {
  description = "Deploy against the local Floci emulator instead of AWS. Real AWS needs an explicit go-ahead."
  type        = bool
  default     = false
}

variable "floci_endpoint" {
  description = "Floci emulator endpoint, used only when use_floci is true."
  type        = string
  default     = "http://localhost:4566"
}

variable "github_repo" {
  description = "GitHub repository (owner/name) allowed to assume the CI role via OIDC. Empty = no OIDC resources."
  type        = string
  default     = ""

  validation {
    condition     = var.github_repo == "" || can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repo))
    error_message = "github_repo must be empty or in owner/name form, without wildcards."
  }
}

variable "budget_limit_usd" {
  description = "Monthly cost budget in USD (lab cap, ADR-0005)."
  type        = number
  default     = 3

  validation {
    condition     = var.budget_limit_usd > 0
    error_message = "budget_limit_usd must be greater than 0."
  }
}

variable "alert_email" {
  description = "Email for budget alerts. Empty = budget without email notifications."
  type        = string
  default     = ""
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days. Keep short for the ephemeral lab."
  type        = number
  default     = 3

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30], var.log_retention_days)
    error_message = "log_retention_days must be one of 1, 3, 5, 7, 14, 30."
  }
}

variable "ssm_automation_document" {
  description = "Name of the Systems Manager automation document fn-acciones may start."
  type        = string
  default     = "opscopilot-*"
}

variable "embedding_model_id" {
  description = "Bedrock embedding model for the Knowledge Base. The vector index dimension (1024) must match it."
  type        = string
  default     = "amazon.titan-embed-text-v2:0"
}

variable "agent_model_id" {
  description = "Bedrock model (or inference profile) ID the agent runtime may invoke. Passed to the agent as MODEL_ID."
  type        = string
  default     = "us.anthropic.claude-haiku-4-5-20251001-v1:0"

  validation {
    condition     = can(regex("^([a-z]{2}\\.)?[a-z0-9-]+\\.[a-z0-9.:-]+$", var.agent_model_id))
    error_message = "agent_model_id must look like a Bedrock model ID, optionally with a regional prefix (e.g. us.)."
  }
}

variable "agent_image_uri" {
  description = "Container image URI for the AgentCore Runtime (arm64). Empty = no runtime is created, because no image exists yet."
  type        = string
  default     = ""
}

variable "lambda_reserved_concurrency" {
  description = "Reserved concurrency per tool Lambda. Real AWS needs at least 10 unreserved units account-wide, so new accounts with the default quota of 10 must set -1 (no reservation)."
  type        = number
  default     = 2

  validation {
    condition     = var.lambda_reserved_concurrency >= -1
    error_message = "lambda_reserved_concurrency must be -1 (none) or a non-negative number."
  }
}
