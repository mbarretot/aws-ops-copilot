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

output "knowledge_base_id" {
  description = "Runbooks Knowledge Base ID (null on Floci, which has no Knowledge Bases)."
  value       = one(aws_bedrockagent_knowledge_base.runbooks[*].id)
}

output "vector_index_arn" {
  description = "ARN of the S3 Vectors index used by the Knowledge Base (null on Floci)."
  value       = one(aws_s3vectors_index.runbooks[*].index_arn)
}

output "tool_function_arns" {
  description = "ARNs of the tool Lambdas, keyed by tool group."
  value       = { for k, f in aws_lambda_function.tool : k => f.arn }
}

output "gateway_url" {
  description = "AgentCore Gateway MCP endpoint (AWS_IAM: callers must SigV4-sign requests)."
  value       = aws_bedrockagentcore_gateway.main.gateway_url
}

output "ecr_repository_url" {
  description = "ECR repository for the agent image."
  value       = aws_ecr_repository.agent.repository_url
}

output "agent_runtime_arn" {
  description = "AgentCore Runtime ARN (null until agent_image_uri is set)."
  value       = one(aws_bedrockagentcore_agent_runtime.agent[*].agent_runtime_arn)
}
