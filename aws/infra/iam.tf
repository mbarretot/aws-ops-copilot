# One least-privilege role per function. Lambda assumes them (fn-runbooks and the tool Lambdas live in lambda.tf).

locals {
  roles = {
    costos     = "${local.name}-fn-costos"
    telemetria = "${local.name}-fn-telemetria"
    acciones   = "${local.name}-fn-acciones"
  }
  log_group_arn = aws_cloudwatch_log_group.main.arn
}

data "aws_iam_policy_document" "lambda_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "fn" {
  for_each           = local.roles
  name               = each.value
  assume_role_policy = data.aws_iam_policy_document.lambda_trust.json
}

# Basic logging, scoped to the project log group only (no AWSLambdaBasicExecutionRole: it uses "*").
data "aws_iam_policy_document" "logging" {
  statement {
    sid       = "WriteProjectLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${local.log_group_arn}:*"]
  }
}

data "aws_iam_policy_document" "costos" {
  source_policy_documents = [data.aws_iam_policy_document.logging.json]
  statement {
    sid       = "CostExplorerRead"
    actions   = ["ce:Get*", "ce:Describe*"]
    resources = ["*"] # Cost Explorer read APIs do not support resource-level permissions
  }
}

data "aws_iam_policy_document" "telemetria" {
  source_policy_documents = [data.aws_iam_policy_document.logging.json]
  statement {
    sid = "LogsInsightsOnProjectGroup"
    actions = [
      "logs:StartQuery",
      "logs:FilterLogEvents",
      "logs:DescribeLogStreams",
    ]
    resources = [local.log_group_arn, "${local.log_group_arn}:*"]
  }
  statement {
    sid       = "LogsQueryResults"
    actions   = ["logs:GetQueryResults", "logs:StopQuery", "logs:DescribeLogGroups", "logs:DescribeQueries"]
    resources = ["*"] # these Logs APIs do not support resource-level permissions
  }
  statement {
    sid       = "XRayRead"
    actions   = ["xray:Get*", "xray:BatchGet*"]
    resources = ["*"] # X-Ray read APIs do not support resource-level permissions
  }
}

data "aws_iam_policy_document" "acciones" {
  source_policy_documents = [data.aws_iam_policy_document.logging.json]
  statement {
    sid       = "StartApprovedAutomation"
    actions   = ["ssm:StartAutomationExecution"]
    resources = ["arn:aws:ssm:${var.region}:${local.account_id}:automation-definition/${var.ssm_automation_document}:*"]
  }
  statement {
    sid       = "PublishApprovals"
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.approvals.arn]
  }
  statement {
    sid       = "UseApprovalsKey"
    actions   = ["kms:GenerateDataKey", "kms:Decrypt"]
    resources = [aws_kms_key.main.arn]
  }
}

resource "aws_iam_role_policy" "fn" {
  for_each = {
    costos     = data.aws_iam_policy_document.costos.json
    telemetria = data.aws_iam_policy_document.telemetria.json
    acciones   = data.aws_iam_policy_document.acciones.json
  }
  name   = "least-privilege"
  role   = aws_iam_role.fn[each.key].id
  policy = each.value
}
