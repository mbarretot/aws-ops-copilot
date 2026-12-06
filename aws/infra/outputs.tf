output "kms_key_arn" {
  description = "ARN of the project CMK."
  value       = aws_kms_key.main.arn
}

output "runbooks_bucket" {
  description = "Name of the runbooks S3 bucket."
  value       = aws_s3_bucket.runbooks.bucket
}

output "approvals_topic_arn" {
  description = "ARN of the approvals SNS topic."
  value       = aws_sns_topic.approvals.arn
}

output "log_group_name" {
  description = "Name of the project CloudWatch log group."
  value       = aws_cloudwatch_log_group.main.name
}

output "role_arns" {
  description = "ARNs of the per-function IAM roles, keyed by function."
  value       = { for k, r in aws_iam_role.fn : k => r.arn }
}

output "github_plan_role_arn" {
  description = "ARN of the GitHub Actions plan-only role (null when OIDC is disabled)."
  value       = one(aws_iam_role.github_plan[*].arn)
}

output "github_oidc_subject" {
  description = "The only OIDC subject allowed to assume the CI role (null when OIDC is disabled)."
  value       = local.oidc_enabled ? local.github_sub : null
}
