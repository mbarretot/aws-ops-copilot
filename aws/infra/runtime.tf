# AgentCore Runtime for the agent container (ADR-0001). ECR always exists; the runtime and its
# role exist only once an image is available (var.agent_image_uri).

locals {
  runtime_enabled = var.agent_image_uri != ""
  # "us.anthropic.x" is an inference profile; IAM needs the profile ARN and the underlying model ARN.
  foundation_model_id = replace(var.agent_model_id, "/^[a-z]{2}\\./", "")
}

resource "aws_ecr_repository" "agent" {
  name                 = "${local.name}-agent"
  image_tag_mutability = "MUTABLE" # lab: reuse the "latest"-style tag
  force_delete         = true      # ephemeral lab: teardown must not be blocked by images

  image_scanning_configuration {
    scan_on_push = true
  }
}

data "aws_iam_policy_document" "runtime_trust" {
  count = local.runtime_enabled ? 1 : 0
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["bedrock-agentcore.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:bedrock-agentcore:${var.region}:${local.account_id}:*"]
    }
  }
}

data "aws_iam_policy_document" "runtime" {
  count = local.runtime_enabled ? 1 : 0
  statement {
    sid       = "PullAgentImage"
    actions   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
    resources = [aws_ecr_repository.agent.arn]
  }
  statement {
    sid       = "EcrAuthToken"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"] # this ECR API does not support resource-level permissions
  }
  statement {
    sid       = "InvokeChosenModelOnly"
    actions   = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
    resources = ["arn:aws:bedrock:*::foundation-model/${local.foundation_model_id}", "arn:aws:bedrock:${var.region}:${local.account_id}:inference-profile/${var.agent_model_id}"]
  }
  statement {
    sid       = "CallTheGateway"
    actions   = ["bedrock-agentcore:InvokeGateway"]
    resources = [aws_bedrockagentcore_gateway.main.gateway_arn]
  }
  statement {
    sid       = "RuntimeLogs"
    actions   = ["logs:CreateLogGroup", "logs:DescribeLogStreams", "logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["arn:aws:logs:${var.region}:${local.account_id}:log-group:/aws/bedrock-agentcore/runtimes/*"]
  }
  statement {
    sid       = "WorkloadIdentityToken"
    actions   = ["bedrock-agentcore:GetWorkloadAccessToken"]
    resources = ["arn:aws:bedrock-agentcore:${var.region}:${local.account_id}:workload-identity-directory/default", "arn:aws:bedrock-agentcore:${var.region}:${local.account_id}:workload-identity-directory/default/workload-identity/*"]
  }
}

resource "aws_iam_role" "runtime" {
  count              = local.runtime_enabled ? 1 : 0
  name               = "${local.name}-runtime"
  assume_role_policy = data.aws_iam_policy_document.runtime_trust[0].json
}

resource "aws_iam_role_policy" "runtime" {
  count  = local.runtime_enabled ? 1 : 0
  name   = "least-privilege"
  role   = aws_iam_role.runtime[0].id
  policy = data.aws_iam_policy_document.runtime[0].json
}

resource "aws_bedrockagentcore_agent_runtime" "agent" {
  count              = local.runtime_enabled ? 1 : 0
  agent_runtime_name = replace("${local.name}_agent", "-", "_") # runtime names allow letters, digits and underscores
  role_arn           = aws_iam_role.runtime[0].arn

  agent_runtime_artifact {
    container_configuration {
      container_uri = var.agent_image_uri
    }
  }

  network_configuration {
    network_mode = "PUBLIC"
  }

  environment_variables = {
    MODEL_ID = var.agent_model_id
    MCP_URL  = aws_bedrockagentcore_gateway.main.gateway_url
  }

  depends_on = [aws_iam_role_policy.runtime]
}
