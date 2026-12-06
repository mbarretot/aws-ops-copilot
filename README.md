# 🤖 AWS Ops Copilot

> Ask **"why did the API go down?"** or **"why did the bill go up?"** and get an answer with citations, built from your AWS costs and runbooks.

![Terraform](https://img.shields.io/badge/IaC-Terraform-7B42BC?logo=terraform&logoColor=white)
![AWS](https://img.shields.io/badge/Cloud-AWS-FF9900?logo=amazonaws&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)
![Tests](https://img.shields.io/badge/tests-66%20pytest%20%7C%2016%20terraform-brightgreen)
![Mode](https://img.shields.io/badge/mode-read--only-blue)

Multi-agent RAG assistant for SRE and FinOps teams. Built on **Bedrock AgentCore** (Runtime + Gateway), **Strands Agents** and **MCP**.

## ✨ Highlights

- 🧠 **Orchestrator + specialist agents**: Costs and Runbooks today, Telemetry and Action planned
- 🔌 **Tools as MCP** behind an AgentCore Gateway (`AWS_IAM`, SigV4-signed)
- 📚 **RAG on runbooks**: Bedrock Knowledge Base on S3 Vectors
- 🔒 **Read-only by design**: no write tool exists ([ADR-0003](adr/adr-0003-read-only-mvp.md))
- 🧪 **Tested without AWS**: pytest with a network guard, `terraform test` on Floci and mocked providers
- 💸 **Ephemeral lab**: one ~30 min real session, 3 USD cap, documented teardown

## 🏗️ Architecture

| View | Diagram |
|---|---|
| C4 context | ![C4 context](docs/AWS_Ops_Copilot_C4_Contexto.gif) |
| Logical | ![Logical architecture](docs/AWS_Ops_Copilot_Arquitectura_Logica.gif) |
| Physical | ![Physical architecture](docs/AWS_Ops_Copilot_Arquitectura_Fisica.gif) |

```mermaid
flowchart LR
    Q[Question] --> O[Orchestrator<br/>AgentCore Runtime]
    O --> C[Costs agent]
    O --> R[Runbooks agent]
    C & R -->|MCP, SigV4| G[AgentCore Gateway]
    G --> L1[Lambda: costs] --> CE[(Cost Explorer)]
    G --> L2[Lambda: runbooks] --> KB[(Knowledge Base<br/>S3 Vectors)]
    O --> A[Answer with citations]
```

## 🧩 What is built

| Component | Status | Where |
|---|---|---|
| Orchestrator + Costs + Runbooks agents | ✅ Done | `aws/src/opscopilot/agents.py` |
| MCP tools (cost by service, anomalies, runbook search) | ✅ Done | `aws/src/opscopilot/tools/` |
| AgentCore Runtime entrypoint | ✅ Done | `aws/src/opscopilot/app.py` |
| Gateway SigV4 signing | ✅ Done (unit-tested) | `aws/src/opscopilot/gateway_auth.py` |
| Terraform: foundation, KB, Lambdas, Gateway, Runtime | ✅ Done (Floci + mocks) | `aws/infra/` |
| Telemetry agent, Action agent with human approval | 🗓️ Planned | Phase 3 |
| Real AWS session | ⏳ Pending, needs owner go-ahead | [checklist](aws/infra/README.md) |

## 🧭 Decisions

| ADR | Decision |
|---|---|
| [0001](adr/adr-0001-agentcore-runtime.md) | Bedrock AgentCore as the agent runtime |
| [0002](adr/adr-0002-tools-as-mcp.md) | Tools exposed as MCP through AgentCore Gateway |
| [0003](adr/adr-0003-read-only-mvp.md) | Read-only MVP, writes only with human approval |
| [0004](adr/adr-0004-iac-terraform.md) | Terraform as the IaC tool |
| [0005](adr/adr-0005-ephemeral-lab.md) | Ephemeral lab: Floci first, one ~30 min AWS session, 3 USD cap |

## 🚀 Run it locally (no AWS account)

```bash
# Agent app: 66 tests, no network, no Bedrock
cd aws && uv venv --python 3.12 && uv pip install -p .venv/bin/python -e . pytest pytest-asyncio
.venv/bin/python -m pytest -q

# Infrastructure on the Floci emulator (http://localhost:4566)
cd infra
make test           # terraform test
make floci-apply    # create on Floci
make floci-destroy  # remove it
```

More: [`aws/README.md`](aws/README.md) (app, MCP auth, env vars) and [`aws/infra/README.md`](aws/infra/README.md) (Terraform, Floci gaps).

## 🔐 How the agent calls the Gateway

| Target | Auth | Selected by |
|---|---|---|
| Local MCP server (`localhost:8000/mcp`) | none | default |
| AgentCore Gateway | SigV4, service `bedrock-agentcore` | Gateway host in `MCP_URL`, or `MCP_AUTH=sigv4` |

The Runtime role may call `bedrock-agentcore:InvokeGateway` on this one gateway ARN only. Credentials come from the default boto3 chain and are never logged.

## 💰 Cost

| Scenario | Estimate |
|---|---|
| One real session (~1 billable hour) | ~0.84 USD likely (0.16 to 4.24) |
| Forgetting `destroy` for 24 h | ~2.79 USD |

Sources and unverified prices: [`cost-estimate.md`](cost-estimate.md).

## ⚠️ Not verified yet

- A signed call into a **real** Gateway (Floci cannot check signatures)
- Several prices in the cost estimate (re-check on the day of the apply)
- Knowledge Base ingestion and the image push (manual real-AWS steps)

## 📁 Layout

| Path | Purpose |
|---|---|
| `aws/src/opscopilot/` | Agents, MCP tools, Lambda handlers, Runtime app |
| `aws/tests/` | pytest suite (dummy credentials, non-loopback sockets blocked) |
| `aws/infra/` | Terraform and its tests |
| `adr/` | Architecture decision records |
| `docs/` | Animated architecture GIFs |
| `odd/tasks/` | Per-phase task tracking and verification evidence |
