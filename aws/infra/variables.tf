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
