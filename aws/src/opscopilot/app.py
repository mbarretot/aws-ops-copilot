"""AgentCore Runtime entrypoint: POST /invocations on :8080 (ADR-0001)."""
import os

from bedrock_agentcore import BedrockAgentCoreApp
from mcp.client.streamable_http import streamablehttp_client
from strands.tools.mcp import MCPClient

from .agents import build_orchestrator, default_model
from .gateway_auth import auth_for

MAX_PROMPT_CHARS = 4000

app = BedrockAgentCoreApp()
_agent = None
_mcp = None


def mcp_transport(url):
    return streamablehttp_client(url, auth=auth_for(url))


def get_agent():
    """Built on first request so importing this module needs no AWS or network."""
    global _agent, _mcp
    if _agent is None:
        # Local MCP server by default; the Gateway URL (signed with SigV4) in AWS.
        url = os.environ.get("MCP_URL", "http://localhost:8000/mcp")
        _mcp = MCPClient(lambda: mcp_transport(url))
        _mcp.start()
        _agent = build_orchestrator(default_model(), _mcp.list_tools_sync())
    return _agent


@app.entrypoint
async def handler(request):
    prompt = request.get("prompt") if isinstance(request, dict) else None
    if not isinstance(prompt, str) or not prompt.strip() or len(prompt) > MAX_PROMPT_CHARS:
        raise ValueError(f"prompt must be a non-empty string of at most {MAX_PROMPT_CHARS} chars")
    async for event in get_agent().stream_async(prompt):
        yield event


if __name__ == "__main__":
    app.run()
