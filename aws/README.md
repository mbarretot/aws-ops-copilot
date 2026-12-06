# AWS Ops Copilot: agent application (Phase 2a)

Python app: orchestrator + Costs and Runbooks agents (Strands Agents), read-only tools exposed over MCP, AgentCore Runtime entrypoint. Read-only by design (ADR-0003): there is no write tool.

| Path | Purpose |
|---|---|
| `src/opscopilot/tools/` | `get_cost_by_service`, `get_cost_anomalies` (Cost Explorer), `search_runbooks` (Knowledge Base) |
| `src/opscopilot/mcp_server.py` | FastMCP server, streamable HTTP on `127.0.0.1:8000/mcp` |
| `src/opscopilot/agents.py` | Specialists as tools + orchestrator; model from `MODEL_ID` |
| `src/opscopilot/app.py` | `BedrockAgentCoreApp`, `POST /invocations` on `:8080` |
| `src/opscopilot/lambda_handlers.py` | Lambda entrypoints for the Gateway targets (`costs_handler`, `runbooks_handler`); the tool name arrives in `context.client_context.custom["bedrockAgentCoreToolName"]` as `<target>___<tool>`, arguments in `event` |
| `Dockerfile` | arm64 image for AgentCore Runtime (non-root, port 8080); build only, never pushed from Floci work |

## Setup

```bash
cd aws
uv venv --python 3.12
uv pip install -p .venv/bin/python -e . pytest pytest-asyncio
```

`mcp` is pinned `<2`: mcp 2.x renamed `FastMCP` and `streamablehttp_client`, and `bedrock-agentcore` still requires `<2`.

## Tests (no network, no AWS, no Bedrock)

```bash
.venv/bin/python -m pytest -q
```

`tests/conftest.py` sets dummy credentials, clears `AWS_PROFILE`, and makes any non-loopback socket connect fail the test. AWS calls use botocore `Stubber`; the model is a scripted fake (`tests/fakes.py`).

## Run locally against Floci

Floci must listen on `http://localhost:4566`. Always use dummy credentials.

```bash
export AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566
.venv/bin/python -m opscopilot.mcp_server      # MCP tools on :8000/mcp
```

Run the agent app (second terminal, same env):

```bash
MCP_URL=http://localhost:8000/mcp .venv/bin/python -m opscopilot.app   # :8080
curl -s localhost:8080/ping
curl -s -XPOST localhost:8080/invocations -H 'content-type: application/json' -d '{"prompt":"..."}'
```

A real answer calls the model through Bedrock, which needs AWS credentials with Bedrock model access and costs money (ADR-0005). Do not do it outside the planned session. Validation errors (empty/oversized prompt) do not call the model.

`KNOWLEDGE_BASE_ID` must be set for `search_runbooks`.

### MCP auth (`src/opscopilot/gateway_auth.py`)

`MCP_URL` defaults to the unsigned local server. If its host matches `<id>.gateway.bedrock-agentcore.<region>.amazonaws.com` (the AgentCore Gateway, `AWS_IAM`), every MCP request is SigV4-signed (service `bedrock-agentcore`, region from the host) with the default boto3 credential chain; missing credentials fail at startup with a clear error. `MCP_AUTH=sigv4` forces signing for another URL (needs `AWS_REGION`), `MCP_AUTH=none` forces unsigned. The caller role needs `bedrock-agentcore:InvokeGateway` on the gateway ARN. Not verified against a real Gateway.

## Floci gaps (verified 2026-12-06)

- Cost Explorer: `get_cost_and_usage` works but returns zero cost for a fixed list of services, so it only proves wiring, not real numbers.
- Cost Anomaly Detection: no monitor exists, so `get_cost_anomalies` returns an empty list with a note.
- `search_runbooks` was not run on Floci: Floci has no Knowledge Bases (`bedrock-agent`). Phase 2b creates the KB on real AWS only.
- Infra gaps (S3 Vectors by ARN, gateway target deletion) are listed in `infra/README.md`.
