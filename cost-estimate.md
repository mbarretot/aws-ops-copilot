# AWS Ops Copilot: cost estimate for the real AWS session

Prepared: 2026-12-06. Region: us-east-1. Currency: USD. Scope: ADR-0005 (one real session of about 30 minutes, hard cap 3 USD, Floci first, destroy right after).

Method: public AWS and Anthropic pages only, no AWS API, CLI or credentials used. Prices that could not be read on a primary page are marked UNVERIFIED. Quantities (questions, tokens, durations) are assumptions of this document, not measurements. Re-verify every price on the day of the apply (see the checklist).

## 1. Assumptions

| Item | Low | Likely | High |
|---|---|---|---|
| Questions asked in the session | 10 | 20 | 30 |
| Model calls per question (orchestrator + agents) | 3 | 6 | 8 |
| Input tokens per call | 2,000 | 3,000 | 4,000 |
| Output tokens per call | 300 | 500 | 600 |
| Guardrail text units (1 unit = 1,000 chars) | boundary only, 3 per question | boundary only, 3 per question | every model call, 14 per call |
| Share of questions that hit Cost Explorer | 30 percent | 25 percent | 50 percent |
| Cost Explorer requests per such question (pagination) | 1 | 2 | 3 |
| Runbook corpus | 50K tokens, 1 MB | 150K tokens, 2 MB | 1M tokens, 10 MB |
| Billed duration of hourly resources | 1 h | 1 h | 2 h (session straddles a clock hour) |
| Model | Claude Haiku 4.5 | Claude Haiku 4.5 | Claude Haiku 4.5 + 10 percent regional endpoint premium |
| AgentCore Runtime (arm) active+idle agent-seconds, size | 1,000 s, 0.25 vCPU, 0.5 GB | 2,200 s, 0.25 vCPU, 1 GB | 9,000 s, 1 vCPU, 2 GB |

Derived: model calls = 30 / 120 / 240; Cost Explorer requests = 3 / 10 / 45.

Model choice: Claude Haiku 4.5 (`anthropic.claude-haiku-4-5`) is listed as open to all Bedrock customers. Claude Haiku 5.5 (`anthropic.claude-haiku-5-5`) exists on Bedrock, but access is "See Access" and its Bedrock price is UNVERIFIED. Haiku 4.5 is used here because its price is corroborated and it is the conservative (higher) option.

## 2. Unit prices used

| Service | Unit price | Status |
|---|---|---|
| Claude Haiku 4.5 (Anthropic list) | 1 USD / 1M input, 5 USD / 1M output | Verified on Anthropic page (not the Bedrock page) |
| Claude Haiku 4.5 on Bedrock | 0.001 USD / 1K input (about 1 USD / 1M) | UNVERIFIED on aws.amazon.com (page did not render the Anthropic table); secondary article only |
| Claude Haiku 5.5 (Anthropic list, prompts up to 100K) | 0.10 USD / 1M input, 0.50 USD / 1M output | Verified on Anthropic page; Bedrock price UNVERIFIED |
| Bedrock regional endpoint premium | +10 percent vs global endpoint | Verified (Anthropic docs); us-east-1 supports Global, US and in-region |
| Titan Text Embeddings V2 | 0.00002 USD / 1K tokens (0.02 / 1M) | Verified on AWS blog snippet via search; aws.amazon.com/bedrock/pricing not rendered. Treat as UNVERIFIED on the pricing page |
| Guardrails content filters | 0.15 USD / 1K text units | Verified |
| Guardrails denied topics | 0.15 USD / 1K text units | Verified |
| Guardrails PII filters | 0.10 USD / 1K text units | Verified |
| Knowledge Base (own vector store) own charge | none listed | UNVERIFIED (page lists charges only for Managed KB, structured retrieval and rerank) |
| Managed Knowledge Base | 5 USD / GB-month index, 1 USD / 1K Retrieve calls, embeddings and parsing 0 | Verified (alternative, see section 7) |
| AgentCore Runtime (arm) | 0.1276 USD / vCPU-hour, 0.0169 USD / GB-hour, per second, 1 s minimum, 128 MB minimum | Verified |
| AgentCore Runtime (x86) | 0.1505 USD / vCPU-hour, 0.0199 USD / GB-hour | Verified |
| AgentCore Gateway | 0.005 USD / 1K invocations; search 0.025 USD / 1K; tool indexing 0.02 USD / 100 tools / month; VPC data 0.006 USD / GB | Verified |
| AgentCore Memory | ingestion 1.00 USD / GB (12 KB min per event), retrieval 0.20 USD / GB, short-term storage 0.10 USD / GB-month | Verified (not used in MVP) |
| AgentCore Identity | 0.010 USD / 1K requests, no charge via Runtime or Gateway | Verified |
| AgentCore free tier | up to 200 USD Free Tier credits for new AWS customers | Verified; eligibility of this account UNVERIFIED |
| OpenSearch Serverless OCU | 0.24 USD / OCU-hour (indexing and search), per second within hour | UNVERIFIED as a rate (implied by page examples, region not stated) |
| OpenSearch Serverless minimum | Classic: 2 OCU (1 index + 1 search); dev/test no standby: 0.5 + 0.5 OCU; NextGen: scales to zero after 10 min idle | Verified on page; older redundant layout of 4 OCU not on page, UNVERIFIED |
| OpenSearch Serverless storage | inconsistent in examples (0.02 and about 0.30 USD / GB-month) | UNVERIFIED |
| S3 Vectors | storage 0.06 USD / GB-month; PUT 0.20 USD / logical GB; queries 2.50 USD / 1M; data processed 0.004 USD / TB (first 100K vectors) | Verified on S3 pricing page (the "per TB" unit is as read, treat as negligible either way) |
| Interface VPC endpoint hour | 0.01 USD / hour / AZ (ENI) | Verified only via a page example, no rate table: treat as UNVERIFIED rate |
| Interface VPC endpoint data | 0.01 USD / GB (first 1 PB) | Verified |
| Interface endpoint partial hour | "Each partial VPC endpoint-hour consumed is billed as a full hour" | Verified |
| KMS customer managed key | 1 USD / month, prorated hourly | Verified |
| KMS key scheduled for deletion | no charge | Verified |
| KMS requests | 0.03 USD / 10K (symmetric, from examples); free 20,000 / month | Verified free tier; rate UNVERIFIED (examples only) |
| CloudWatch Logs ingestion (standard) | 0.50 USD / GB | UNVERIFIED on the pricing page (examples and secondary sources) |
| CloudWatch Logs storage | 0.03 USD / GB-month | UNVERIFIED (secondary) |
| CloudWatch Logs Insights | 0.005 USD / GB scanned | UNVERIFIED (secondary) |
| CloudWatch Logs free tier | 5 GB / month (ingestion, storage, scan) | Verified |
| X-Ray | 5 USD / 1M traces recorded, 0.50 USD / 1M retrieved or scanned | UNVERIFIED (secondary sources) |
| X-Ray free tier | 100,000 recorded, 1,000,000 retrieved or scanned / month | Verified (AWS CloudWatch page for the retrieved figure; recorded figure from secondary) |
| SNS standard publish | 0.50 USD / 1M requests; first 1M free; email 2.00 USD / 100K | UNVERIFIED (FAQ via search, pricing page tables not rendered) |
| Lambda | 0.20 USD / 1M requests, 0.0000166667 USD / GB-s (x86); free 1M requests and 400,000 GB-s / month | Verified |
| S3 Standard storage and PUT | not shown by the page | UNVERIFIED |
| S3 GET | 0.0004 USD / 1K | Verified |
| Cost Explorer API | 0.01 USD / request (primary billing view) | Verified; whether each paginated page counts as a request is UNVERIFIED (assumed yes) |
| AWS Budgets | monitoring and notification free; first 2 action-enabled budgets free, then 0.10 USD / day each | Verified; count of free monitoring budgets UNVERIFIED |
| Systems Manager, IAM Identity Center | not used in MVP / free | Not priced here |

## 3. Scenario A (recommended baseline): one session, billed as 1 hour, Lambdas in VPC, S3 Vectors

Formula per line: unit price x quantity. All amounts in USD.

| Item | Calculation (likely) | Low | Likely | High |
|---|---|---|---|---|
| Claude Haiku 4.5 | 120 calls x (3,000 x 1/1M + 500 x 5/1M) = 0.36 + 0.30 | 0.105 | 0.660 | 1.848 |
| Guardrails (content + denied topics + PII = 0.40 / 1K units) | 20 q x 3 units x 0.40 / 1000 | 0.012 | 0.024 | 1.344 |
| Titan Embeddings V2 | 150K tokens x 0.02 / 1M | 0.001 | 0.003 | 0.020 |
| S3 Vectors (storage, PUT, query) | 2 MB PUT x 0.20 / GB + queries | 0.001 | 0.001 | 0.002 |
| AgentCore Runtime (arm) | 2,200 s x (0.25 x 0.1276 + 1 x 0.0169) / 3600 | 0.011 | 0.030 | 0.400 |
| AgentCore Gateway | 80 calls x 0.005 / 1K + indexing worst case 0.02 | 0.001 | 0.020 | 0.020 |
| AgentCore Memory / Identity | not used | 0.000 | 0.000 | 0.010 |
| Lambda (3 tool targets) | inside free tier | 0.000 | 0.000 | 0.003 |
| Interface endpoints | 4 endpoints x 2 AZ x 0.01 x 1 h | 0.080 | 0.080 | 0.160 |
| KMS | 1 key x 1 USD / 730 h x 1 h; high: key alive 24 h | 0.001 | 0.001 | 0.030 |
| CloudWatch Logs | 5 MB x 0.50 / GB (free tier covers it) | 0.001 | 0.003 | 0.100 |
| X-Ray | under 100K traces (free) | 0.000 | 0.000 | 0.005 |
| SNS | under 1M requests (free) | 0.000 | 0.000 | 0.001 |
| Cost Explorer API | 10 requests x 0.01 | 0.030 | 0.100 | 0.450 |
| S3 runbooks bucket | under 10 MB, few PUT | 0.001 | 0.001 | 0.005 |
| AWS Budgets | 1 budget | 0.000 | 0.000 | 0.000 |
| **Total A (S3 Vectors)** | | **0.24** | **0.92** | **4.40** |
| Margin vs 3 USD cap | | 2.76 | 2.08 | -1.40 |

Variant A with OpenSearch Serverless instead of S3 Vectors (add 1 h of OCUs, remove the S3 Vectors line; low = dev/test 1 OCU, likely = classic 2 OCU, high = 4 OCU UNVERIFIED layout):

| Item | Low | Likely | High |
|---|---|---|---|
| OCU cost | 1 x 0.24 = 0.24 | 2 x 0.24 = 0.48 | 4 x 0.24 = 0.96 |
| **Total A (OpenSearch Serverless)** | **0.48** | **1.40** | **5.36** |
| Margin vs 3 USD cap | 2.52 | 1.60 | -2.36 |

The High column exceeds the cap on purpose: it stacks 30 questions, 8 calls each, guardrails on every call, a 1 vCPU / 2 GB runtime and 2 billed hours. The drivers are model tokens (1.85), guardrails per call (1.34), Runtime (0.40) and Cost Explorer (0.45). The levers that remove the overrun are listed in section 8.

## 4. Scenario B: same as A, Lambdas outside the VPC (no interface endpoints)

| Item | Low | Likely | High |
|---|---|---|---|
| Total A (S3 Vectors) | 0.24 | 0.92 | 4.40 |
| Remove interface endpoints | -0.08 | -0.08 | -0.16 |
| **Total B (S3 Vectors)** | **0.16** | **0.84** | **4.24** |
| **Total B (OpenSearch Serverless)** | **0.40** | **1.32** | **5.20** |
| Margin vs 3 USD cap (S3 Vectors) | 2.84 | 2.16 | -1.24 |

Practical finding: the endpoint list (logs, xray, ssm, kms) has no Cost Explorer endpoint. A Costs-agent Lambda inside the VPC cannot reach the Cost Explorer API without a NAT gateway or another path. Whether a PrivateLink endpoint for Cost Explorer exists is UNVERIFIED here, and the NAT gateway hourly price was not on the VPC pricing page fetched (UNVERIFIED). Scenario A as drawn is therefore incomplete or costs more than shown.

## 5. Scenario C (what-if): destroy forgotten for 24 hours

Main hourly items per day, all verified or flagged as above:

| Hourly item | Per hour | Per day |
|---|---|---|
| 4 interface endpoints x 2 AZ | 0.08 | 1.92 |
| OpenSearch Serverless dev/test (1 OCU) | 0.24 | 5.76 |
| OpenSearch Serverless classic (2 OCU) | 0.48 | 11.52 |
| OpenSearch Serverless 4 OCU (UNVERIFIED layout) | 0.96 | 23.04 |
| S3 Vectors (idle, 2 MB) | about 0 | about 0 |
| KMS key | 0.0014 | 0.033 |
| AgentCore Runtime idle (memory reclaimed after 120 s) | about 0 | about 0 |
| Gateway tool indexing | 0.02 / month | about 0.001 |

Totals (session of scenario A likely, plus 23 more hours of hourly items):

| Case | Total | vs 3 USD cap |
|---|---|---|
| C1: S3 Vectors, endpoints in VPC | 0.92 + 23 x 0.08 + 0.03 = 2.79 | 0.21 under |
| C2: S3 Vectors, Lambdas outside VPC (no endpoints) | 0.84 + 0.03 = 0.87 | 2.13 under |
| C3: OpenSearch dev/test, endpoints | 0.92 + 5.76 + 1.84 + 0.03 = 8.55 | 5.55 over |
| C4: OpenSearch classic 2 OCU, endpoints | 0.92 + 11.52 + 1.84 + 0.03 = 14.31 | 11.31 over |
| C5: OpenSearch classic 2 OCU, no endpoints | 0.84 + 11.52 + 0.03 = 12.39 | 9.39 over |

Conclusion: with OpenSearch Serverless a forgotten stack breaks the cap in about 6 hours (dev/test) or 3 hours (2 OCU). With S3 Vectors and no endpoints, a forgotten stack costs almost nothing per day.

## 6. Costs that persist after destroy

| Item | Behavior | How to avoid |
|---|---|---|
| KMS CMK | Scheduled-for-deletion keys are not charged (verified). Deletion window is 7 days (`main.tf`). The key is billed prorated hourly only while enabled | Destroy the same day; do not create the key days before the session |
| CloudWatch log group | Stored logs bill per GB-month after the 5 GB free tier. Terraform sets retention by `log_retention_days` (allowed 1, 3, 5, 7, 14, 30) | Use `log_retention_days = 1`; destroy deletes the group. Check AgentCore and Lambda auto-created groups (`/aws/lambda/*`, AgentCore groups) are destroyed or retained 1 day |
| S3 buckets | Leftover objects bill storage and fail destroy if not empty | `force_destroy = true` (ADR-0005 IMP-002); verify bucket gone |
| S3 Vectors bucket and index | Storage 0.06 USD / GB-month, negligible | Included in destroy; verify |
| Bedrock model invocation logs, Guardrails, KB | No standing charge found for self-managed KB (UNVERIFIED) | Destroy KB and data sources |
| AWS Budgets | Monitoring budgets free; first 2 action-enabled free. Budget is meant to outlive the session | Keep 1 monitoring budget; do not enable budget actions beyond 2 |
| ECR images (if container deployment) | Billed in ECR (stated on AgentCore page); price UNVERIFIED | Prefer direct code deployment (billed at S3 rates) or delete the repository |
| Cost Explorer, Budgets email | No charge | none |

Final check after destroy: list resources by tag `project=aws-ops-copilot` in the console (Tag Editor) and the Billing console next day.

## 7. Vector store options compared

Supported Bedrock Knowledge Base vector stores today (docs page "Prerequisites for using a vector store you created for a knowledge base"): OpenSearch Serverless, OpenSearch Managed clusters, Amazon S3 Vectors, Amazon Aurora (RDS), Neptune Analytics (GraphRAG), Pinecone, Redis Enterprise Cloud, MongoDB Atlas. The Bedrock pricing page also lists a Managed Knowledge Base (no vector store to run).

| Option | Idle cost per hour | Session (1 h) | Notes |
|---|---|---|---|
| S3 Vectors | about 0 | under 0.01 | Pay per use; floating-point only; metadata limit 1 KB per vector, 35 keys, which constrains hierarchical chunking; best for infrequent queries |
| OpenSearch Serverless dev/test | 0.24 | 0.24 | 0.5 + 0.5 OCU, no redundancy; supports binary vectors; whether Bedrock quick-create picks dev/test is UNVERIFIED, so create the collection in Terraform |
| OpenSearch Serverless classic | 0.48 | 0.48 | minimum 2 OCU per page; 0.96 or more if redundant layout applies (UNVERIFIED) |
| Managed Knowledge Base | none (storage 5 USD / GB-month, 1 USD / 1K Retrieve) | under 0.05 for 20 queries | Embeddings and parsing 0 USD; Terraform support and ADR fit UNVERIFIED |

## 8. Recommendation

1. Vector store: S3 Vectors. It is supported by Bedrock KB, costs under 0.01 USD per session and has no hourly charge if destroy is forgotten. Avoid OpenSearch Serverless for this lab (ADR-0005 IMP-003).
2. Lambdas: outside the VPC for the first real session (scenario B). Saves only 0.08 USD, but removes 1.92 USD / day of forgotten-endpoint exposure and avoids the missing Cost Explorer path. Run the in-VPC layout only as a separate, deliberately short test.
3. Model: Claude Haiku 4.5 with `max_tokens` capped (500) and a hard limit of 20 questions. Check Haiku 5.5 price on the Bedrock page on the day; if it matches the Anthropic list (0.10 / 0.50 per 1M), model cost drops about 10x.
4. Guardrails: apply at boundaries only (user input and final answer), not on every inter-agent call. This alone removes about 1.3 USD from the High case.
5. Session discipline: apply, run the script of at most 20 questions, destroy. Hard stop at 40 minutes. Do not start before clock minute :00 to :20 so the hourly resources do not straddle two clock hours.
6. Result vs cap: scenario B (S3 Vectors) is 0.16 / 0.84 / 4.24 against 3.00; Likely leaves 2.16 margin. The High case exceeds the cap only when assumptions stack, and the limits in items 3 to 5 bring it under.

## 9. Pre-flight checklist before the real apply

| Done | Check |
|---|---|
| [ ] | AWS Budget with an alert at 3 USD (and a forecast alert) exists and notifies by email (ADR-0005 IMP-004) |
| [ ] | `terraform apply` and `terraform destroy` ran clean against Floci |
| [ ] | Prices in section 2 re-checked on aws.amazon.com on the day, especially every UNVERIFIED row; this file updated |
| [ ] | Bedrock model access granted for the chosen Claude model and Titan V2; model and endpoint type (global) confirmed |
| [ ] | Free Tier credits and eligibility checked in the Billing console (AgentCore credits UNVERIFIED) |
| [ ] | `log_retention_days = 1`, `force_destroy = true`, tags `project=aws-ops-copilot` on every resource |
| [ ] | Vector store set to S3 Vectors; no OpenSearch collection in the plan (`terraform plan` reviewed) |
| [ ] | Lambdas outside VPC, or NAT/Cost Explorer path resolved if inside |
| [ ] | One documented destroy command (for example `make destroy`) tested; a second terminal ready with it |
| [ ] | Timer set to 40 minutes; question list capped at 20; guardrails at boundaries only |
| [ ] | Explicit go-ahead from the owner for the deploy (CLAUDE.md rule) |
| [ ] | After destroy: tag search shows zero resources; KMS key shows "pending deletion"; Billing page checked next day |

## 10. Verified and unverified prices with sources

Fetched on 2026-12-06. Pages did not show a publication date except where noted.

| Price | Status | Source |
|---|---|---|
| AgentCore Runtime, Gateway, Memory, Identity, Policy, free tier | Verified | https://aws.amazon.com/bedrock/agentcore/pricing/ |
| Guardrails per 1K text units | Verified | https://aws.amazon.com/bedrock/pricing/ |
| Managed KB: index 5 USD / GB-month, Retrieve 1 USD / 1K | Verified | https://aws.amazon.com/bedrock/pricing/ |
| Self-managed KB has no own charge | UNVERIFIED | https://aws.amazon.com/bedrock/pricing/ (no such charge listed; absence only) |
| Claude Haiku 4.5 and 5.5 list prices, regional +10 percent | Verified (Anthropic, not Bedrock) | https://platform.claude.com/docs/en/about-claude/pricing |
| Claude price on Bedrock (Haiku 4.5 about 0.001 / 1K input) | UNVERIFIED | https://dev.classmethod.jp/en/articles/claude-haiku-4-5-bedrock/ (secondary) |
| Claude Haiku model IDs and us-east-1 availability | Verified | https://platform.claude.com/docs/en/build-with-claude/claude-in-amazon-bedrock |
| Titan Text Embeddings V2, 0.00002 / 1K | UNVERIFIED on pricing page | https://aws.amazon.com/blogs/machine-learning/get-started-with-amazon-titan-text-embeddings-v2-a-new-state-of-the-art-embeddings-model-on-amazon-bedrock/ (found via search snippet; page body not readable) |
| KB supported vector stores | Verified | https://docs.aws.amazon.com/bedrock/latest/userguide/knowledge-base-setup.html |
| OpenSearch Serverless OCU 0.24 / hour | UNVERIFIED (implied by examples) | https://aws.amazon.com/opensearch-service/pricing/ |
| OpenSearch Serverless minimums (classic 2, dev/test 0.5 + 0.5, NextGen scale to zero) | Verified | https://aws.amazon.com/opensearch-service/pricing/ ; capacity model: https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless-scaling.html |
| OpenSearch Serverless storage price | UNVERIFIED (examples inconsistent) | https://aws.amazon.com/opensearch-service/pricing/ |
| S3 Vectors storage, PUT, query | Verified | https://aws.amazon.com/s3/pricing/ |
| S3 Standard storage and PUT | UNVERIFIED | https://aws.amazon.com/s3/pricing/ (table did not load) |
| S3 GET 0.0004 / 1K | Verified | https://aws.amazon.com/s3/pricing/ |
| Interface endpoint 0.01 / hour per ENI (AZ) | UNVERIFIED rate (page example only) | https://aws.amazon.com/privatelink/pricing/ |
| Interface endpoint 0.01 / GB, partial hour billed as full hour | Verified | https://aws.amazon.com/privatelink/pricing/ |
| KMS 1 USD / key / month prorated hourly, free 20,000 requests, no charge when pending deletion | Verified | https://aws.amazon.com/kms/pricing/ |
| KMS 0.03 / 10K requests | UNVERIFIED (examples only) | https://aws.amazon.com/kms/pricing/ |
| CloudWatch Logs 0.50 / GB ingestion, 0.03 / GB-month, Insights 0.005 / GB | UNVERIFIED (rate tables not in fetched text) | https://aws.amazon.com/cloudwatch/pricing/ (examples); secondary: https://repost.aws/ article via search |
| CloudWatch Logs free tier 5 GB | Verified | https://aws.amazon.com/cloudwatch/pricing/ |
| X-Ray 5 USD / 1M recorded, 0.50 / 1M retrieved, free tiers | UNVERIFIED (secondary) | https://aws.amazon.com/cloudwatch/pricing/ (free tier line), https://cloudacademy.com/blog/aws-x-ray-distributed-tracing-system/amp/ |
| SNS 0.50 / 1M requests, first 1M free | UNVERIFIED | https://aws.amazon.com/sns/faqs/ (via search); https://aws.amazon.com/sns/pricing/ tables not readable |
| Lambda free tier, 0.20 / 1M requests, 0.0000166667 / GB-s | Verified | https://aws.amazon.com/lambda/pricing/ |
| Cost Explorer API 0.01 / request | Verified (pagination rule UNVERIFIED) | https://aws.amazon.com/aws-cost-management/aws-cost-explorer/pricing/ |
| AWS Budgets: monitoring free, first 2 action-enabled free, then 0.10 / day | Verified | https://aws.amazon.com/aws-cost-management/aws-budgets/pricing/ |
| NAT gateway and Cost Explorer VPC endpoint | UNVERIFIED | https://aws.amazon.com/vpc/pricing/ (no PrivateLink or NAT rate found in fetched text) |
| Workload quantities (questions, tokens, seconds) | Assumption | Section 1 |
