# AWS Ops Copilot: Terraform (Phase 1 foundation + Phase 2b managed plane)

Foundation: KMS CMK, S3 runbooks bucket, SNS approvals topic, CloudWatch log group, three least-privilege Lambda roles (`fn-costos`, `fn-telemetria`, `fn-acciones`), an AWS Budget and a plan-only GitHub OIDC role. Region: `us-east-1`.

Managed plane (Phase 2b, read-only, ADR-0003):

| File | What |
|---|---|
| `knowledge_base.tf` | S3 Vectors bucket + index (1024-d, cosine), Bedrock Knowledge Base (Titan Text Embeddings v2), S3 data source on the runbooks bucket, least-privilege KB role |
| `lambda.tf` | Two tool Lambdas (`costs`, `runbooks`; python3.12, arm64, outside the VPC), zipped from `../src/opscopilot` with `archive_file`; new `fn-runbooks` role (`bedrock:Retrieve` on this KB only) |
| `gateway.tf` | AgentCore Gateway (MCP, `AWS_IAM`), gateway service role (`lambda:InvokeFunction` on the two functions), one target per Lambda with inline tool schemas that mirror `src/opscopilot/mcp_server.py` |
| `runtime.tf` | ECR repository (scan on push, `force_delete`) and, only when `agent_image_uri` is set, the AgentCore Runtime plus its role |

The Gateway publishes tools as `<target>___<tool>` (for example `costs___get_cost_by_service`); the agent code strips the prefix. There is no Action or telemetry Lambda yet (Phase 3).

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
| Knowledge Base, data source, KB role | `count = local.kb_enabled ? 1 : 0` | Floci gap: `bedrock-agent` (`/knowledgebases`) is not implemented. |
| S3 Vectors bucket and index | `count = local.kb_enabled ? 1 : 0` | Floci gap: Get/List by `vectorBucketArn` returns 404 (`vector bucket null`), which the provider uses on refresh and destroy. |
| Gateway targets | `for_each = var.use_floci ? {} : local.gateway_tools` | Floci gap: deleting a target leaves it in `DELETING` forever (a second delete call removes it), so `destroy` hangs. Gateway, Lambdas, ECR and Runtime do apply and destroy cleanly. |
| Runtime and its role | `agent_image_uri == ""` | No image exists yet. On Floci pass any dummy URI (`-var agent_image_uri=000000000000.dkr.ecr.us-east-1.amazonaws.com/opscopilot-agent:dummy`); nothing is pulled. |

The runbooks Lambda gets `KNOWLEDGE_BASE_ID=floci-no-kb` on Floci. Schemas, KB, vector index and every IAM policy are asserted in `tests/real_managed_plane.tftest.hcl` (mocked provider, applied against mocks: no network). Floci-side checks live in `tests/managed_plane.tftest.hcl`.

The real-AWS paths are covered by `tests/real_config.tftest.hcl`, which uses a mocked provider: no network, no credentials.

## Real AWS checklist (ADR-0005: one session of about 30 min, 3 USD cap)

1. Explicit go-ahead from the owner for this session. Never from CI.
2. Create the budget first: `alert_email` is required, the budget alerts at 80% and 100% of `budget_limit_usd` (default 3).
3. Verify the cost estimate for the session is under the cap, and re-verify prices (cost-estimate.md marks Titan v2 embeddings, KB with own vector store and ECR storage as UNVERIFIED).
   Also check: model access granted for the chosen Claude model and Titan v2; `lambda_reserved_concurrency` needs at least 10 unreserved units account-wide (new accounts with a quota of 10 must pass `-var lambda_reserved_concurrency=-1`).
4. Use short-lived credentials from IAM Identity Center (see below), never long-lived keys.
5. `terraform apply -var alert_email=you@example.com` (never `-var use_floci=true`). The runtime is not created yet: no image exists.
6. Build and push the agent image (arm64) to the new ECR repo, then apply again with the image:
   ```sh
   terraform output -raw ecr_repository_url
   docker build --platform linux/arm64 -t <ecr_repository_url>:v1 ../        # from aws/infra: context is aws/
   aws ecr get-login-password | docker login --username AWS --password-stdin <registry>
   docker push <ecr_repository_url>:v1
   terraform apply -var alert_email=you@example.com -var agent_image_uri=<ecr_repository_url>:v1
   ```
7. Upload runbooks to the bucket and start the Knowledge Base ingestion job (Terraform does not run it): `aws bedrock-agent start-ingestion-job --knowledge-base-id <id> --data-source-id <id>`. Until then `search_runbooks` returns no passages.
8. The Gateway uses `AWS_IAM`: the agent signs MCP requests with SigV4 (service `bedrock-agentcore`) using the Runtime role credentials; the role has `bedrock-agentcore:InvokeGateway` on this gateway ARN only. Not verified against a real Gateway: the first real run must confirm the signed `initialize` and `tools/list` calls return 200 (Floci cannot check the signature).
9. Teardown with one command: `terraform destroy -var alert_email=you@example.com` (same `-var agent_image_uri` if it was set). ECR `force_delete` and the vector bucket `force_destroy` remove images and vectors.
10. Verify nothing remains:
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
