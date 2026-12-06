# GitHub Actions OIDC, plan-only. Created only on real AWS and only when github_repo is set.
# Applying from CI is out of scope for the lab: this role cannot create or change anything.
locals {
  oidc_enabled = var.github_repo != "" && !var.use_floci
  github_sub   = "repo:${var.github_repo}:ref:refs/heads/main"
}

resource "aws_iam_openid_connect_provider" "github" {
  count          = local.oidc_enabled ? 1 : 0
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "github_trust" {
  count = local.oidc_enabled ? 1 : 0
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github[0].arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [local.github_sub]
    }
  }
}

resource "aws_iam_role" "github_plan" {
  count              = local.oidc_enabled ? 1 : 0
  name               = "${local.name}-github-plan"
  assume_role_policy = data.aws_iam_policy_document.github_trust[0].json
}

# Explicit minimal list for `terraform plan` (refresh) of this stack. Not ReadOnlyAccess.
data "aws_iam_policy_document" "github_plan" {
  count = local.oidc_enabled ? 1 : 0

  statement {
    sid       = "KmsRead"
    actions   = ["kms:DescribeKey", "kms:GetKeyPolicy", "kms:GetKeyRotationStatus", "kms:ListResourceTags"]
    resources = ["arn:aws:kms:${var.region}:${local.account_id}:key/*"] # key id unknown at policy time
  }
  statement {
    sid       = "KmsAliasList"
    actions   = ["kms:ListAliases"]
    resources = ["*"] # list API: no resource-level permissions
  }
  statement {
    sid = "S3BucketRead"
    actions = [
      "s3:ListBucket", "s3:GetBucketAcl", "s3:GetBucketCORS", "s3:GetBucketLocation", "s3:GetBucketLogging",
      "s3:GetBucketObjectLockConfiguration", "s3:GetBucketOwnershipControls", "s3:GetBucketPolicy",
      "s3:GetBucketPublicAccessBlock", "s3:GetBucketRequestPayment", "s3:GetBucketTagging", "s3:GetBucketVersioning",
      "s3:GetBucketWebsite", "s3:GetAccelerateConfiguration", "s3:GetEncryptionConfiguration",
      "s3:GetLifecycleConfiguration", "s3:GetReplicationConfiguration",
    ]
    resources = [aws_s3_bucket.runbooks.arn]
  }
  statement {
    sid       = "SnsRead"
    actions   = ["sns:GetTopicAttributes", "sns:ListTagsForResource"]
    resources = [aws_sns_topic.approvals.arn]
  }
  statement {
    sid       = "LogsRead"
    actions   = ["logs:ListTagsForResource", "logs:ListTagsLogGroup"]
    resources = [local.log_group_arn]
  }
  statement {
    sid       = "LogsDescribe"
    actions   = ["logs:DescribeLogGroups"]
    resources = ["*"] # list API: no resource-level permissions
  }
  statement {
    sid = "IamRead"
    actions = [
      "iam:GetRole", "iam:GetRolePolicy", "iam:ListRolePolicies", "iam:ListAttachedRolePolicies",
      "iam:ListInstanceProfilesForRole", "iam:GetOpenIDConnectProvider",
    ]
    resources = [
      "arn:aws:iam::${local.account_id}:role/${local.name}-*",
      aws_iam_openid_connect_provider.github[0].arn,
    ]
  }
  statement {
    sid       = "BudgetsRead"
    actions   = ["budgets:ViewBudget", "budgets:DescribeBudgetActionsForBudget"]
    resources = ["arn:aws:budgets::${local.account_id}:budget/${local.name}-*"]
  }
  statement {
    sid       = "Identity"
    actions   = ["sts:GetCallerIdentity"] # always allowed; listed for clarity
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "github_plan" {
  count  = local.oidc_enabled ? 1 : 0
  name   = "plan-only"
  role   = aws_iam_role.github_plan[0].id
  policy = data.aws_iam_policy_document.github_plan[0].json
}
