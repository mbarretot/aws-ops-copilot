import json
import socket
import threading
import time

import pytest
import uvicorn
from mcp import ClientSession
from mcp.client.streamable_http import streamablehttp_client
from mcp.shared.memory import create_connected_server_and_client_session

from opscopilot import mcp_server
from opscopilot.tools import costs

CE_RESULT = {
    "ResultsByTime": [
        {
            "TimePeriod": {"Start": "2026-12-01", "End": "2026-12-02"},
            "Groups": [{"Keys": ["Amazon S3"], "Metrics": {"UnblendedCost": {"Amount": "2", "Unit": "USD"}}}],
        }
    ]
}


@pytest.fixture
def ce(stubbed_client, monkeypatch):
    client, stub = stubbed_client("ce")
    stub.add_response("get_cost_and_usage", CE_RESULT)
    monkeypatch.setattr(costs, "_ce", lambda: client)
    with stub:
        yield


def test_only_read_tools_exposed():
    names = {t.name for t in mcp_server.mcp._tool_manager.list_tools()}
    assert names == {"get_cost_by_service", "get_cost_anomalies", "search_runbooks"}


async def test_list_and_call_in_memory(ce):
    async with create_connected_server_and_client_session(mcp_server.mcp._mcp_server) as session:
        tools = {t.name: t for t in (await session.list_tools()).tools}
        assert set(tools) == {"get_cost_by_service", "get_cost_anomalies", "search_runbooks"}
        assert tools["get_cost_by_service"].description
        res = await session.call_tool("get_cost_by_service", {"start": "2026-12-01", "end": "2026-12-02"})
        assert not res.isError
        assert json.loads(res.content[0].text)["total"] == 2.0


async def test_bad_input_is_tool_error():
    async with create_connected_server_and_client_session(mcp_server.mcp._mcp_server) as session:
        res = await session.call_tool("get_cost_by_service", {"start": "nope", "end": "2026-12-02"})
        assert res.isError


async def test_streamable_http_localhost(ce):
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    server = uvicorn.Server(uvicorn.Config(mcp_server.mcp.streamable_http_app(), host="127.0.0.1", port=port, log_level="error"))
    thread = threading.Thread(target=server.run, daemon=True)
    thread.start()
    while not server.started:
        time.sleep(0.02)
    try:
        async with streamablehttp_client(f"http://127.0.0.1:{port}/mcp") as (r, w, _):
            async with ClientSession(r, w) as session:
                await session.initialize()
                assert len((await session.list_tools()).tools) == 3
                res = await session.call_tool("get_cost_by_service", {"start": "2026-12-01", "end": "2026-12-02"})
                assert json.loads(res.content[0].text)["services"][0]["service"] == "Amazon S3"
    finally:
        server.should_exit = True
        thread.join(5)
