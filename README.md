# AWS Ops Copilot

Multi-agent RAG assistant that answers "why did the API go down?" and "why did the bill go up?" by querying telemetry, costs and runbooks of an AWS organization, and proposes remedies that a human approves.

> Status: Phase 1 (foundation in Terraform, tested on Floci only). Single cloud: AWS. This is an ephemeral lab: one short real AWS session, destroyed right after ([ADR-0005](adr/adr-0005-ephemeral-lab.md)).

## Architecture

| View | Diagram |
|---|---|
| C4 context | ![C4 context](docs/AWS_Ops_Copilot_C4_Contexto.gif) |
| Logical | ![Logical architecture](docs/AWS_Ops_Copilot_Arquitectura_Logica.gif) |
| Physical | ![Physical architecture](docs/AWS_Ops_Copilot_Arquitectura_Fisica.gif) |

Flow: question, orchestrator, agents in parallel (Costs, Telemetry, Runbooks, Action), answer with citations, proposal, human approval, action, audit log. The MVP is read-only.

## Decisions

| ADR | Decision |
|---|---|
| [0001](adr/adr-0001-agentcore-runtime.md) | Bedrock AgentCore as the agent runtime |
| [0002](adr/adr-0002-tools-as-mcp.md) | Tools exposed as MCP through AgentCore Gateway |
| [0003](adr/adr-0003-read-only-mvp.md) | Read-only MVP, writes only with human approval |
| [0004](adr/adr-0004-iac-terraform.md) | Terraform as the IaC tool |
| [0005](adr/adr-0005-ephemeral-lab.md) | Ephemeral lab: Floci first, one ~30 minute AWS session, 3 USD cap |

## Run it locally (Floci, no AWS account)

Requires Terraform and the Floci emulator on `http://localhost:4566`.

```bash
cd aws/infra
make test           # terraform test
make floci-apply    # create the foundation on Floci
make floci-destroy  # remove it
```

Real AWS needs an explicit go-ahead. See the checklist in [`aws/infra/README.md`](aws/infra/README.md) and the [cost estimate](cost-estimate.md).

## Layout

| Path | Purpose |
|---|---|
| `aws/infra/` | Terraform foundation (KMS, S3, SNS, IAM roles, budget, OIDC) |
| `adr/` | Architecture decision records |
| `docs/` | Animated architecture GIFs only |
| `odd/tasks/` | Task tracking per feature |

Scope, agents, ADRs and phases: Obsidian note `Proyectos/Copiloto de operaciones en AWS`.
