---
title: "ADR-0004: Use Terraform as the IaC tool"
status: "Accepted"
date: "2026-12-06"
authors: "Miguel (project owner)"
tags: ["architecture", "decision", "iac"]
supersedes: ""
superseded_by: ""
---

# ADR-0004: Use Terraform as the IaC tool

## Status

Proposed | **Accepted** | Rejected | Superseded | Deprecated

## Context

AWS Ops Copilot needs infrastructure as code for IAM Identity Center, Bedrock AgentCore, Knowledge Bases, S3, Lambda and observability. Constraints:

- Single cloud (AWS). No Azure.
- Free/serverless tiers, budgets on, documented teardown.
- Changes are tested against the Floci emulator (`floci-aws`, :4566) before any real AWS deploy.
- Real deploys and destroys need explicit approval.
- The Obsidian note lists "Terraform/CDK" for Phase 1; the choice was open.

## Decision

Use **Terraform** (HCL) for all infrastructure under `aws/`.

Rationale: declarative plan/apply workflow with a reviewable `plan` before any real change, a mature AWS provider, a transferable skill for the portfolio, and simple pointing of provider endpoints at Floci for local tests.

## Consequences

### Positive

- **POS-001**: `terraform plan` gives an explicit diff to approve before any real deploy.
- **POS-002**: Provider endpoint overrides allow testing against Floci.
- **POS-003**: Large ecosystem and documentation; skill reusable outside AWS.
- **POS-004**: `terraform destroy` supports the documented teardown requirement.

### Negative

- **NEG-001**: State management is required (remote backend or local state, plus locking).
- **NEG-002**: Terraform is under the BUSL license since v1.6; OpenTofu is the open-source fork.
- **NEG-003**: New AWS/Bedrock AgentCore features may reach the provider later than CloudFormation/CDK. Verify provider coverage before each phase.
- **NEG-004**: HCL is less expressive than a general-purpose language for loops and conditionals.

## Alternatives Considered

### AWS CDK

- **ALT-001**: **Description**: Infrastructure in TypeScript/Python that synthesizes to CloudFormation.
- **ALT-002**: **Rejection Reason**: Not chosen by the owner. Ties the project to CloudFormation and AWS only; weaker fit with the Floci-first workflow.

### OpenTofu

- **ALT-003**: **Description**: Open-source (MPL) fork of Terraform, HCL-compatible.
- **ALT-004**: **Rejection Reason**: Not chosen by the owner. Near-identical workflow. Can be revisited if the BUSL license becomes a problem; HCL code stays portable.

### Raw CloudFormation

- **ALT-005**: **Description**: Hand-written YAML/JSON templates.
- **ALT-006**: **Rejection Reason**: Verbose and hard to maintain at this scope.

## Implementation Notes

- **IMP-001**: Code lives in `aws/`. Pin Terraform and provider versions.
- **IMP-002**: Use a `floci` variable or profile to switch provider endpoints to `http://localhost:4566`.
- **IMP-003**: No `apply` or `destroy` on real AWS without explicit go-ahead.
- **IMP-004**: Decide the state backend (local vs S3) in Phase 1. Record it as its own ADR if it is non-trivial.
- **IMP-005**: Phase 1 also covers GitHub Actions OIDC for CI.

## References

- **REF-001**: Obsidian note `Proyectos/Copiloto de operaciones en AWS` (ADR table, phases).
- **REF-002**: ADR-001 to ADR-003 in that note (still proposed).
- **REF-003**: https://developer.hashicorp.com/terraform
