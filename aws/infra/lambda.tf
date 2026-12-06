# Two read-only tool Lambdas behind the AgentCore Gateway (ADR-0002, ADR-0003).
# Outside the VPC on purpose: Cost Explorer has no VPC endpoint (cost-estimate.md section 6).

locals {
  src_dir = "${path.module}/../src"

  # Without a KB (Floci) the runbooks tool still deploys, pointing at a placeholder id.
  kb_id  = local.kb_enabled ? one(aws_bedrockagent_knowledge_base.runbooks[*].id) : "floci-no-kb"
  kb_arn = local.kb_enabled ? one(aws_bedrockagent_knowledge_base.runbooks[*].arn) : "arn:aws:bedrock:${var.region}:${local.account_id}:knowledge-base/${local.kb_id}"
}

# Pure Python plus boto3 from the Lambda runtime: only the tool modules and handlers are shipped.
data "archive_file" "tools" {
  type             = "zip"
  source_dir       = local.src_dir
  output_path      = "${path.module}/.terraform/opscopilot-tools.zip"
  output_file_mode = "0666" # stable hash across machines
  excludes = setunion(
    fileset(local.src_dir, "**/__pycache__/**"),
    fileset(local.src_dir, "*.egg-info/**"),
    ["opscopilot/agents.py", "opscopilot/app.py", "opscopilot/mcp_server.py"], # need strands/mcp, not used by the Lambdas
  )
}

resource "aws_iam_role" "fn_runbooks" {
  name               = "${local.name}-fn-runbooks"
  assume_role_policy = data.aws_iam_policy_document.lambda_trust.json
}

data "aws_iam_policy_document" "fn_runbooks" {
  source_policy_documents = [data.aws_iam_policy_document.logging.json]
  statement {
    sid       = "RetrieveFromRunbooksKb"
    actions   = ["bedrock:Retrieve"]
    resources = [local.kb_arn]
  }
}

resource "aws_iam_role_policy" "fn_runbooks" {
  name   = "least-privilege"
  role   = aws_iam_role.fn_runbooks.id
  policy = data.aws_iam_policy_document.fn_runbooks.json
}

locals {
  tools = {
    costs = {
      role    = aws_iam_role.fn["costos"].arn
      handler = "opscopilot.lambda_handlers.costs_handler"
      env     = {}
    }
    runbooks = {
      role    = aws_iam_role.fn_runbooks.arn
      handler = "opscopilot.lambda_handlers.runbooks_handler"
      env     = { KNOWLEDGE_BASE_ID = local.kb_id }
    }
  }
}

resource "aws_lambda_function" "tool" {
  for_each = local.tools

  function_name = "${local.name}-tool-${each.key}"
  role          = each.value.role
  handler       = each.value.handler
  runtime       = "python3.12"
  architectures = ["arm64"]
  memory_size   = 256
  timeout       = 30

  filename         = data.archive_file.tools.output_path
  source_code_hash = data.archive_file.tools.output_base64sha256

  reserved_concurrent_executions = var.lambda_reserved_concurrency

  # Reuse the project log group (retention from log_retention_days); X-Ray stays off (no tracing_config).
  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.main.name
  }

  dynamic "environment" {
    for_each = length(each.value.env) > 0 ? [each.value.env] : []
    content {
      variables = environment.value
    }
  }

  depends_on = [aws_iam_role_policy.fn, aws_iam_role_policy.fn_runbooks]
}
