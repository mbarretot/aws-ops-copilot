---
title: "ADR-0005: Ephemeral lab, Floci first then one short AWS session"
status: "Accepted"
date: "2026-12-06"
authors: "Miguel (project owner)"
tags: ["architecture", "decision", "cost", "iac"]
supersedes: ""
superseded_by: ""
---

# ADR-0005: Ephemeral lab, Floci first then one short AWS session

## Status

Proposed | **Accepted** | Rejected | Superseded | Deprecated

## Context

AWS Ops Copilot is a lab, not a long-running service. The owner's constraints:

- A real AWS session lasts about 30 minutes.
- Total real-AWS budget: 3 USD at most.
- All infrastructure is created with IaC (Terraform, ADR-0004), never by hand.
- Real deploys and destroys need explicit go-ahead.
- Floci (`floci-aws`, :4566) is available as a local AWS emulator.

Cost is driven by hourly-billed resources (interface VPC endpoints, and the Knowledge Base vector store if OpenSearch Serverless is used). Forgetting to destroy them is the main risk. AWS Budgets alerts are delayed and do not stop resources.

## Decision

1. Develop and test the Terraform against Floci first. Iterate there until `apply` and `destroy` run clean.
2. Run one short real-AWS session (about 30 minutes) with `terraform apply`, a demo, then `terraform destroy`.
3. Treat the 3 USD budget as a hard cap for real AWS. Estimate cost per session hour, plus anything that persists after destroy.
4. Keep `destroy` as a single documented command in the repo, and tag every resource.

## Consequences

### Positive

- **POS-001**: Almost all iteration costs nothing (Floci).
- **POS-002**: The budget is bounded by session length, not by the month.
- **POS-003**: Forces reproducible, fully destroyable infrastructure.

### Negative

- **NEG-001**: Floci may not emulate every service (for example AgentCore, Bedrock Knowledge Bases). Some parts can only be validated on real AWS.
- **NEG-002**: A forgotten resource can exceed the budget quickly. Budgets alerts do not stop spend; discipline and a documented destroy are the real control.
- **NEG-003**: Some costs outlive destroy (KMS key deletion window, CloudWatch log groups). Use short retention and tags.

## Alternatives Considered

### Always-on environment

- **ALT-001**: **Description**: Keep the stack deployed for the whole month.
- **ALT-002**: **Rejection Reason**: Exceeds the 3 USD budget and the lab goal.

### Real AWS only

- **ALT-003**: **Description**: Iterate directly on AWS without an emulator.
- **ALT-004**: **Rejection Reason**: Every failed attempt costs money and time.

## Implementation Notes

- **IMP-001**: Switch provider endpoints to `http://localhost:4566` with a variable (see ADR-0004 IMP-002).
- **IMP-002**: Use `force_destroy` on buckets, short log retention and a tag such as `project=aws-ops-copilot`.
- **IMP-003**: Pick the Knowledge Base vector store in the cost estimate. Prefer the cheapest option that works. Verify all prices before the real run, because the figures discussed so far are estimates.
- **IMP-004**: Create an AWS Budget with an alert at 3 USD before the first real apply.
- **IMP-005**: Record the cost estimate per session hour in the Obsidian note (costs table).

## References

- **REF-001**: ADR-0004 (Terraform as IaC tool).
- **REF-002**: Obsidian note `Proyectos/Copiloto de operaciones en AWS` (phases, costs).
