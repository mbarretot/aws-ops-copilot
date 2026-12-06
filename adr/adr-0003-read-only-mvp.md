---
title: "ADR-0003: Read-only MVP, writes only with human approval"
status: "Accepted"
date: "2026-12-06"
authors: "Miguel (project owner)"
tags: ["architecture", "decision", "safety"]
supersedes: ""
superseded_by: ""
---

# ADR-0003: Read-only MVP, writes only with human approval

## Status

Proposed | **Accepted** | Rejected | Superseded | Deprecated

## Context

An assistant that can change AWS resources on its own is a risk. The system should first prove it can diagnose, and only then act, always under human control. The lab also has a small budget, so unintended changes are costly.

## Decision

- **MVP (Phases 1 and 2):** no write action runs. The Costs, Telemetry and Runbooks tools use read-only roles. The Action agent may only propose a remedy.
- **Phase 3:** the Action agent can execute a remedy through Systems Manager only after an explicit human approval. The proposal is sent through SNS, the approver answers, and the result is written to the audit log.
- Every executed action is recorded. Bedrock Guardrails filter model inputs and outputs.

The `fn-acciones` role exists since Phase 1, but no Lambda uses it until Phase 3.

## Consequences

### Positive

- **POS-001**: A wrong diagnosis cannot change the environment during the MVP.
- **POS-002**: Approval and audit trail are explicit and testable.
- **POS-003**: Smaller permissions in the first phases.

### Negative

- **NEG-001**: Remediation stays manual until Phase 3.
- **NEG-002**: Human approval adds latency to incident response.
- **NEG-003**: The approval channel (SNS plus Slack) becomes a dependency.

## Alternatives Considered

### Autonomous actions

- **ALT-001**: **Description**: The agent executes remedies without approval.
- **ALT-002**: **Rejection Reason**: Unacceptable risk and not needed to prove value.

### Never act (advisory only)

- **ALT-003**: **Description**: The system only diagnoses and recommends.
- **ALT-004**: **Rejection Reason**: Loses the human-in-the-loop action flow that is part of the project goal.

## Implementation Notes

- **IMP-001**: Keep the `fn-acciones` Lambda out of the stack until Phase 3. Add `iam:PassRole` and the exact automation document names then.
- **IMP-002**: Approval flow: propose, SNS to approver, approval, execute, audit log (steps 7 to 9 of the C4 diagram).
- **IMP-003**: Test the approval path on Floci with a fake approver before any real session.

## References

- **REF-001**: ADR-0001, ADR-0002.
- **REF-002**: `aws/infra/iam.tf` (`fn-acciones` role) and the C4/logical diagrams.
