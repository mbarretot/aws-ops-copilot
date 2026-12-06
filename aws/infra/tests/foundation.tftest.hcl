# Runs against Floci only. Never remove use_floci.
variables {
  use_floci = true
}

run "foundation_plan" {
  command = plan

  assert {
    condition     = aws_kms_key.main.enable_key_rotation && aws_kms_key.main.deletion_window_in_days == 7
    error_message = "CMK must rotate and use the minimum deletion window."
  }
  assert {
    condition     = aws_kms_alias.main.name == "alias/opscopilot"
    error_message = "CMK alias must be alias/opscopilot."
  }
  assert {
    condition     = aws_s3_bucket.runbooks.force_destroy
    error_message = "Runbooks bucket must be force_destroy for the ephemeral lab."
  }
  assert {
    condition     = alltrue([aws_s3_bucket_public_access_block.runbooks.block_public_acls, aws_s3_bucket_public_access_block.runbooks.block_public_policy, aws_s3_bucket_public_access_block.runbooks.ignore_public_acls, aws_s3_bucket_public_access_block.runbooks.restrict_public_buckets])
    error_message = "All four public access blocks must be on."
  }
  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.runbooks.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "aws:kms"
    error_message = "Runbooks bucket must use SSE-KMS."
  }
  assert {
    condition     = aws_sns_topic.approvals.name == "opscopilot-approvals"
    error_message = "SNS topic name must be opscopilot-approvals."
  }
  assert {
    condition     = aws_cloudwatch_log_group.main.retention_in_days == 3
    error_message = "Log group retention must default to 3 days."
  }
  assert {
    condition     = toset(keys(aws_iam_role.fn)) == toset(["costos", "telemetria", "acciones"])
    error_message = "Expected exactly three function roles."
  }
}

run "iam_least_privilege" {
  command = apply # policy documents depend on resource ARNs unknown at plan time

  assert {
    condition     = alltrue([for r in aws_iam_role.fn : strcontains(r.assume_role_policy, "lambda.amazonaws.com")])
    error_message = "Every function role must be assumable by Lambda only."
  }
  assert {
    condition     = !strcontains(data.aws_iam_policy_document.costos.json, "ce:Update") && !strcontains(data.aws_iam_policy_document.costos.json, "ce:Create") && !strcontains(data.aws_iam_policy_document.costos.json, "ce:Delete")
    error_message = "Costs role must be read-only."
  }
  assert {
    condition     = strcontains(data.aws_iam_policy_document.acciones.json, "ssm:StartAutomationExecution") && strcontains(data.aws_iam_policy_document.acciones.json, "sns:Publish")
    error_message = "Actions role must start SSM automation and publish approvals."
  }
  assert {
    condition     = !strcontains(data.aws_iam_policy_document.telemetria.json, "logs:*") && !strcontains(data.aws_iam_policy_document.acciones.json, "ssm:*")
    error_message = "No service-wide wildcard actions."
  }
}

run "budget_and_oidc_skipped_on_floci" {
  command = plan

  variables {
    github_repo = "owner/repo"
  }

  assert {
    condition     = length(aws_budgets_budget.lab) == 0
    error_message = "Budget must be skipped on Floci."
  }
  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 0 && length(aws_iam_role.github_plan) == 0
    error_message = "OIDC resources must be skipped on Floci."
  }
}

run "apply_on_floci" {
  command = apply

  assert {
    condition     = length(output.role_arns) == 3
    error_message = "Expected three role ARNs."
  }
}
