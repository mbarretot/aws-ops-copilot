"""Local MCP server (streamable HTTP). Same tool contract AgentCore Gateway will expose (ADR-0002).

Read-only on purpose: there is no write tool at all in the MVP (ADR-0003).
"""
from mcp.server.fastmcp import FastMCP

from .tools.costs import get_cost_anomalies, get_cost_by_service
from .tools.runbooks import search_runbooks

mcp = FastMCP("opscopilot-tools", host="127.0.0.1", port=8000)

for _tool in (get_cost_by_service, get_cost_anomalies, search_runbooks):
    mcp.tool()(_tool)

if __name__ == "__main__":
    mcp.run(transport="streamable-http")  # serves http://127.0.0.1:8000/mcp
