---
title: "ADR-0002: Agent tools exposed as MCP through AgentCore Gateway"
status: "Accepted"
date: "2026-12-06"
authors: "Miguel (project owner)"
tags: ["architecture", "decision", "tools", "mcp"]
supersedes: ""
superseded_by: ""
---

# ADR-0002: Agent tools exposed as MCP through AgentCore Gateway

## Status

Proposed | **Accepted** | Rejected | Superseded | Deprecated

## Context

The agents must read costs (Cost Explorer), telemetry (CloudWatch Logs Insights, X-Ray) and, later, run approved remediations (Systems Manager). Giving each agent direct AWS SDK access couples agent code to AWS APIs and spreads IAM permissions across the runtime.

## Decision

Expose every capability as a **tool behind AgentCore Gateway, using MCP**. Each tool is a Lambda target:

- `fn-costos`: Cost Explorer and Cost Anomaly Detection reads.
- `fn-telemetria`: CloudWatch Logs Insights and X-Ray reads.
- `fn-acciones`: Systems Manager automation, only after human approval (ADR-0003).

Each Lambda has its own least-privilege IAM role. The three roles already exist in `aws/infra/iam.tf` (Phase 1).

## Consequences

### Positive

- **POS-001**: Agents depend on a tool contract, not on AWS APIs. APIs can change without touching agent code.
- **POS-002**: One IAM role per tool keeps permissions small and auditable.
- **POS-003**: Tools can be tested alone, and could be reused by other MCP clients.

### Negative

- **NEG-001**: One more hop (agent, Gateway, Lambda) adds latency and a place to fail.
- **NEG-002**: Tool schemas must be written and kept in sync with the Lambdas.
- **NEG-003**: Gateway authentication and target configuration add setup work.

## Alternatives Considered

### Direct SDK calls from the agents

- **ALT-001**: **Description**: Agent code calls AWS APIs with the runtime role.
- **ALT-002**: **Rejection Reason**: Couples agents to AWS APIs and concentrates broad permissions in one role.

### Action groups of classic Bedrock Agents

- **ALT-003**: **Description**: Tools defined as action groups with OpenAPI schemas.
- **ALT-004**: **Rejection Reason**: Tied to classic agents, which ADR-0001 did not select.

## Implementation Notes

- **IMP-001**: Define each tool with a small JSON schema and a read-only default.
- **IMP-002**: Gateway targets are created with Terraform (`aws_bedrockagentcore_gateway_target`) in Phase 2.
- **IMP-003**: Log every tool call for the audit trail described in the main flow.

## References

- **REF-001**: ADR-0001, ADR-0003.
- **REF-002**: `aws/infra/iam.tf` (tool roles).
