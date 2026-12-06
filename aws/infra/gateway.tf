# AgentCore Gateway (MCP, AWS_IAM) exposing the two tool Lambdas. Tool names and argument
# schemas mirror aws/src/opscopilot/mcp_server.py. The Gateway publishes each tool as
# "<target>___<tool>" (e.g. costs___get_cost_by_service).

locals {

  gateway_tools = {
    costs = {
      get_cost_by_service = {
        description = "Unblended AWS cost grouped by service for a date range (max 93 days). Returns per-service amounts, total and a source string to cite."
        properties = {
          start       = { type = "string", description = "First day, ISO date YYYY-MM-DD (inclusive)." }
          end         = { type = "string", description = "Last day, ISO date YYYY-MM-DD (exclusive); max 93 days after start." }
          granularity = { type = "string", description = "DAILY or MONTHLY. Defaults to DAILY." }
        }
        required = ["start", "end"]
      }
      get_cost_anomalies = {
        description = "Cost anomalies detected by AWS Cost Anomaly Detection monitors for a date range (max 93 days). Returns anomalies and a source string to cite."
        properties = {
          start = { type = "string", description = "First day, ISO date YYYY-MM-DD." }
          end   = { type = "string", description = "Last day, ISO date YYYY-MM-DD; max 93 days after start." }
        }
        required = ["start", "end"]
      }
    }
    runbooks = {
      search_runbooks = {
        description = "Search the runbook knowledge base. Returns passages with text, score and source (S3 URI to cite)."
        properties = {
          query = { type = "string", description = "Natural-language question or symptom (1..1000 chars)." }
          top_k = { type = "integer", description = "Number of passages to return, 1..10. Defaults to 5." }
        }
        required = ["query"]
      }
    }
  }
}

data "aws_iam_policy_document" "gateway_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["bedrock-agentcore.amazonaws.com"]
    }
    # The gateway ARN is unknown before creation (and would be a cycle), so trust is scoped to this account.
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

data "aws_iam_policy_document" "gateway" {
  statement {
    sid       = "InvokeToolLambdasOnly"
    actions   = ["lambda:InvokeFunction"]
    resources = [for f in aws_lambda_function.tool : f.arn]
  }
}

resource "aws_iam_role" "gateway" {
  name               = "${local.name}-gateway"
  assume_role_policy = data.aws_iam_policy_document.gateway_trust.json
}

resource "aws_iam_role_policy" "gateway" {
  name   = "least-privilege"
  role   = aws_iam_role.gateway.id
  policy = data.aws_iam_policy_document.gateway.json
}

# Same-account function: the identity policy above is enough, no aws_lambda_permission needed
# (AgentCore devguide, "Access a Lambda function").
resource "aws_bedrockagentcore_gateway" "main" {
  name            = "${local.name}-gateway"
  role_arn        = aws_iam_role.gateway.arn
  authorizer_type = "AWS_IAM"
  protocol_type   = "MCP"

  depends_on = [aws_iam_role_policy.gateway]
}

# Floci gap: deleting a target leaves it in DELETING forever (a second DeleteGatewayTarget call removes
# it), so the provider waits out its delete timeout and destroy hangs. Targets exist only on real AWS.
resource "aws_bedrockagentcore_gateway_target" "tool" {
  for_each = var.use_floci ? {} : local.gateway_tools

  gateway_identifier = aws_bedrockagentcore_gateway.main.gateway_id
  name               = each.key

  credential_provider_configuration {
    gateway_iam_role {}
  }

  target_configuration {
    mcp {
      lambda {
        lambda_arn = aws_lambda_function.tool[each.key].arn
        tool_schema {
          dynamic "inline_payload" {
            for_each = each.value
            content {
              name        = inline_payload.key
              description = inline_payload.value.description
              input_schema {
                type = "object"
                dynamic "property" {
                  for_each = inline_payload.value.properties
                  content {
                    name        = property.key
                    type        = property.value.type
                    description = property.value.description
                    required    = contains(inline_payload.value.required, property.key)
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
