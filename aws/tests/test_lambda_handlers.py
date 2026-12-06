"""Gateway Lambda contract: event = tool arguments, tool name in context.client_context.custom."""
import json
from types import SimpleNamespace

import pytest

from opscopilot import lambda_handlers as lh


def ctx(tool: str):
    # AgentCore Gateway prefixes the tool name with "<target_name>___"
    return SimpleNamespace(client_context=SimpleNamespace(custom={"bedrockAgentCoreToolName": tool}))


def test_costs_dispatch_strips_target_prefix(monkeypatch):
    seen = {}
    monkeypatch.setitem(lh.COSTS_TOOLS, "get_cost_by_service", lambda **kw: seen.update(kw) or {"total": 1.5})
    out = lh.costs_handler({"start": "2026-01-01", "end": "2026-01-02"}, ctx("costs___get_cost_by_service"))
    assert out == {"total": 1.5}
    assert seen == {"start": "2026-01-01", "end": "2026-01-02"}


def test_costs_anomalies_dispatch(monkeypatch):
    monkeypatch.setitem(lh.COSTS_TOOLS, "get_cost_anomalies", lambda **kw: {"anomalies": []})
    assert lh.costs_handler({"start": "a", "end": "b"}, ctx("costs___get_cost_anomalies")) == {"anomalies": []}


def test_runbooks_dispatch(monkeypatch):
    monkeypatch.setitem(lh.RUNBOOKS_TOOLS, "search_runbooks", lambda **kw: {"passages": [], "q": kw["query"]})
    assert lh.runbooks_handler({"query": "x"}, ctx("runbooks___search_runbooks"))["q"] == "x"


def test_result_is_json_serializable(monkeypatch):
    monkeypatch.setitem(lh.RUNBOOKS_TOOLS, "search_runbooks", lambda **kw: {"passages": [], "source": "s"})
    json.dumps(lh.runbooks_handler({"query": "x"}, ctx("runbooks___search_runbooks")))


@pytest.mark.parametrize("tool", ["costs___nope", "nope", "costs___search_runbooks", ""])
def test_unknown_tool_is_clean_error(tool):
    out = lh.costs_handler({}, ctx(tool))
    assert out == {"error": "unknown tool"}


def test_missing_context_is_clean_error():
    assert lh.costs_handler({}, SimpleNamespace(client_context=None)) == {"error": "unknown tool"}


def test_validation_error_is_returned_not_raised():
    out = lh.runbooks_handler({"query": ""}, ctx("runbooks___search_runbooks"))
    assert "error" in out and "query" in out["error"]


def test_bad_arguments_are_clean_error():
    out = lh.costs_handler({"bogus": 1}, ctx("costs___get_cost_by_service"))
    assert out == {"error": "invalid arguments"}


def test_tool_error_passes_safe_message(monkeypatch):
    monkeypatch.delenv("KNOWLEDGE_BASE_ID", raising=False)
    out = lh.runbooks_handler({"query": "x"}, ctx("runbooks___search_runbooks"))
    assert out == {"error": "KNOWLEDGE_BASE_ID is not set"}


def test_unexpected_exception_hides_details(monkeypatch):
    def boom(**kw):
        raise RuntimeError("arn:aws:iam::123456789012:role/x")

    monkeypatch.setitem(lh.COSTS_TOOLS, "get_cost_anomalies", boom)
    out = lh.costs_handler({"start": "a", "end": "b"}, ctx("costs___get_cost_anomalies"))
    assert out == {"error": "internal error"}
