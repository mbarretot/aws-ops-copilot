# AWS Ops Copilot: Terraform foundation (Phase 1)

KMS CMK, S3 runbooks bucket, SNS approvals topic, CloudWatch log group, three least-privilege Lambda roles (`fn-costos`, `fn-telemetria`, `fn-acciones`), an AWS Budget and a plan-only GitHub OIDC role. No Lambdas yet. Region: `us-east-1`.

## Run on Floci

Floci must be running on `localhost:4566`. No AWS account or credentials needed (`use_floci = true` uses dummy credentials).

```sh
make floci-up-check   # health check
make validate         # init + validate
make test             # terraform test (Floci + mocked real-AWS paths)
make floci-apply
make floci-plan       # must show no changes
make floci-destroy
```

`make test` creates and destroys its own resources in Floci. Always pass `-var use_floci=true` or `-var-file=local.tfvars` if you run `terraform` by hand: the default is `use_floci = false` (real AWS).

## What is skipped on Floci

| Resource | Condition | Why |
|---|---|---|
| `aws_budgets_budget.lab` | `count = var.use_floci ? 0 : 1` | Not exercised on Floci; verified only with a mocked provider. |
| GitHub OIDC provider and role | `github_repo != "" && !use_floci` | Account-level identity provider; off by default. |

The real-AWS paths are covered by `tests/real_config.tftest.hcl`, which uses a mocked provider: no network, no credentials.

## Real AWS checklist (ADR-0005: one session of about 30 min, 3 USD cap)

1. Explicit go-ahead from the owner for this session. Never from CI.
2. Create the budget first: `alert_email` is required, the budget alerts at 80% and 100% of `budget_limit_usd` (default 3).
3. Verify the cost estimate for the session is under the cap.
4. Use short-lived credentials from IAM Identity Center (see below), never long-lived keys.
5. `terraform apply -var alert_email=you@example.com` (never `-var use_floci=true`).
6. Teardown with one command: `terraform destroy -var alert_email=you@example.com`.
7. Verify nothing remains:
   ```sh
   aws resourcegroupstaggingapi get-resources --region us-east-1 \
     --tag-filters Key=project,Values=aws-ops-copilot
   ```
   The result must be empty. The CMK stays in `PendingDeletion` for 7 days (the minimum) and is not billed while pending deletion.

## GitHub OIDC (optional, real AWS only)

Set `github_repo = "owner/name"`. Trust is limited to `repo:owner/name:ref:refs/heads/main`. The role is plan-only with an explicit minimal permission list (not `ReadOnlyAccess`). Applying from CI is out of scope for the lab.

## Manual prerequisite: IAM Identity Center

IAM Identity Center is an organization-level service, cannot be emulated by Floci and is not managed here: enabling it affects the whole AWS organization, not just this lab. Enable it and create a permission set by hand before the real session, then log in with `aws sso login`.

## Notes

- State is local (`terraform.tfstate`, git-ignored). The lab is ephemeral, so no remote backend.
- The log group uses default encryption: a CMK would need a CloudWatch Logs key policy.
- `ssm_automation_document` defaults to `opscopilot-*`: tighten it to exact document names when they exist.
