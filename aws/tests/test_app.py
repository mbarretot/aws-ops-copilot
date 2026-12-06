import json

import pytest
from starlette.testclient import TestClient

from opscopilot import app as app_mod


class FakeAgent:
    def __init__(self):
        self.prompts = []

    async def stream_async(self, prompt):
        self.prompts.append(prompt)
        yield {"data": "hola "}
        yield {"data": "mundo"}


@pytest.fixture
def agent(monkeypatch):
    fake = FakeAgent()
    monkeypatch.setattr(app_mod, "get_agent", lambda: fake)
    return fake


async def collect(prompt_payload):
    return [e async for e in app_mod.handler(prompt_payload)]


async def test_streams_events(agent):
    events = await collect({"prompt": "why did the bill go up?"})
    assert events == [{"data": "hola "}, {"data": "mundo"}]
    assert agent.prompts == ["why did the bill go up?"]


@pytest.mark.parametrize("payload", [{}, {"prompt": None}, {"prompt": 5}, {"prompt": ""}, {"prompt": "   "}, {"prompt": "x" * 4001}])
async def test_rejects_bad_prompt(agent, payload):
    with pytest.raises(ValueError):
        await collect(payload)
    assert agent.prompts == []


def test_import_needs_no_aws():
    assert app_mod._agent is None  # built lazily, not at import


def test_invocations_endpoint(agent):
    resp = TestClient(app_mod.app).post("/invocations", json={"prompt": "hi"})
    assert resp.status_code == 200
    assert "hola " in resp.text and "mundo" in resp.text
