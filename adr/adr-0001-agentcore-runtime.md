---
title: "ADR-0001: Bedrock AgentCore as the agent runtime"
status: "Accepted"
date: "2026-12-06"
authors: "Miguel (project owner)"
tags: ["architecture", "decision", "agents"]
supersedes: ""
superseded_by: ""
---

# ADR-0001: Bedrock AgentCore as the agent runtime

## Status

Proposed | **Accepted** | Rejected | Superseded | Deprecated

## Context

AWS Ops Copilot needs an orchestrator that classifies a question (incident, cost, knowledge) and delegates in parallel to four agents (Costs, Telemetry, Runbooks, Action), then synthesizes an answer with citations. It must expose tools to the agents, keep memory, and stay inside the lab constraints: Terraform (ADR-0004), Floci-first testing and a 30-minute, 3 USD real session (ADR-0005).

## Decision

Use **Amazon Bedrock AgentCore**:

- **AgentCore Runtime** hosts the orchestrator and the agents.
- **AgentCore Gateway** exposes the tools (see ADR-0002).
- **Bedrock Knowledge Bases** remain the RAG store for the Runbooks agent.
- Models are invoked through Bedrock with Guardrails on inputs and outputs.

Supporting evidence checked on 2026-12-06:

- The Terraform AWS provider in use (v6.75.0) has `aws_bedrockagentcore_agent_runtime`, `aws_bedrockagentcore_gateway`, `aws_bedrockagentcore_gateway_target`, `aws_bedrockagentcore_memory` and `aws_bedrockagent_knowledge_base`, so the stack can be written as IaC.
- The local Floci emulator (v2.5.0) lists `bedrock-agentcore`, `bedrock-agentcore-control` and `bedrock` among its services. How deep its support goes is not yet verified.

## Consequences

### Positive

- **POS-001**: One runtime for the orchestrator and all agents, with parallel delegation under our control.
- **POS-002**: Gateway gives a single, MCP-compatible place for tools and their authentication.
- **POS-003**: Managed memory and runtime avoid running our own agent infrastructure.
- **POS-004**: Matches the physical diagram: managed plane outside the VPC, tools in Lambda.

### Negative

- **NEG-001**: Newer service with less public documentation and fewer examples than classic Bedrock Agents.
- **NEG-002**: Pricing and free-tier behavior are not verified. They must be checked in the cost estimate before the real session.
- **NEG-003**: Floci support for AgentCore may be partial, so some behavior can only be validated on real AWS.
- **NEG-004**: We write the orchestration logic ourselves instead of using a prebuilt agent loop.

## Alternatives Considered

### Classic Bedrock Agents

- **ALT-001**: **Description**: `aws_bedrockagent_agent` with action groups and agent collaborators for multi-agent setups.
- **ALT-002**: **Rejection Reason**: Less control over orchestration and parallelism, and tools are tied to action groups instead of MCP. Remains the fallback if AgentCore proves unusable in the lab.

### Self-managed orchestration (Lambda or Step Functions)

- **ALT-003**: **Description**: Orchestrator written as state machine or Lambda code.
- **ALT-004**: **Rejection Reason**: More code to build and maintain, with no benefit for a short-lived lab.

## Implementation Notes

- **IMP-001**: Phase 2 builds the Costs agent and the Runbooks agent end to end. Provision Runtime, Gateway and Knowledge Base with Terraform under `aws/infra/`.
- **IMP-002**: Validate on Floci first. Record every service Floci does not emulate in `aws/infra/README.md`.
- **IMP-003**: Choose the Knowledge Base vector store in the cost estimate (S3 Vectors is the cheap candidate).
- **IMP-004**: Success criterion: the orchestrator answers a cost question and a runbook question with citations in one real session.

## References

- **REF-001**: ADR-0002 (tools as MCP), ADR-0003 (read-only MVP), ADR-0004 (Terraform), ADR-0005 (ephemeral lab).
- **REF-002**: Terraform AWS provider resources listed above.
