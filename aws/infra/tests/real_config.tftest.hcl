# Real-AWS code paths (use_floci = false) checked with a MOCKED provider:
# no credentials, no network, no AWS call of any kind.
mock_provider "aws" {
  override_during = plan

  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

override_data {
  target = data.aws_caller_identity.current
  values = { account_id = "123456789012" }
}

variables {
  use_floci        = false
  github_repo      = "owner/repo"
  budget_limit_usd = 3
  alert_email      = "ops@example.com"
}

run "oidc_trust_limited_to_main" {
  command = plan

  assert {
    condition     = output.github_oidc_subject == "repo:owner/repo:ref:refs/heads/main"
    error_message = "OIDC trust must be limited to the main branch of github_repo."
  }
  assert {
    condition     = !strcontains(output.github_oidc_subject, "*")
    error_message = "OIDC subject must contain no wildcard."
  }
}

run "budget_on_real_aws" {
  command = plan

  assert {
    condition     = length(aws_budgets_budget.lab) == 1 && aws_budgets_budget.lab[0].limit_amount == "3" && aws_budgets_budget.lab[0].limit_unit == "USD"
    error_message = "Budget must be 3 USD on real AWS."
  }
  assert {
    condition     = length(aws_budgets_budget.lab[0].notification) == 2
    error_message = "Budget needs 80% and 100% notifications."
  }
}

run "oidc_off_without_repo" {
  command = plan

  variables {
    github_repo = ""
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 0 && output.github_oidc_subject == null
    error_message = "No OIDC resources when github_repo is empty."
  }
}
