import pytest
from fakes import ScriptedModel
from strands import tool

from opscopilot import agents
from opscopilot.tools import costs, runbooks

COST_SRC = "aws-cost-explorer:get_cost_and_usage:2026-12-01..2026-12-02:DAILY"
RB_SRC = "s3://bucket/runbooks/restart.md"


@pytest.fixture
def tools(stubbed_client, monkeypatch):
    monkeypatch.setenv("KNOWLEDGE_BASE_ID", "KB12345678")
    ce, ce_stub = stubbed_client("ce")
    ce_stub.add_response("get_cost_and_usage", {"ResultsByTime": []})
    rt, rt_stub = stubbed_client("bedrock-agent-runtime")
    rt_stub.add_response(
        "retrieve",
        {"retrievalResults": [{"content": {"text": "Restart it"}, "score": 0.9, "location": {"type": "S3", "s3Location": {"uri": RB_SRC}}}]},
    )
    monkeypatch.setattr(costs, "_ce", lambda: ce)
    monkeypatch.setattr(runbooks, "_runtime", lambda: rt)
    with ce_stub, rt_stub:
        yield [tool(costs.get_cost_by_service), tool(costs.get_cost_anomalies), tool(runbooks.search_runbooks)], ce_stub, rt_stub


def test_cost_question_goes_to_costs_specialist(tools):
    tool_list, ce_stub, rt_stub = tools
    model = ScriptedModel()
    answer = str(agents.build_orchestrator(model, tool_list)("Why did my AWS bill go up?"))
    assert [c[0] for c in model.calls] == ["ask_costs_agent", "get_cost_by_service"]
    assert COST_SRC in answer
    ce_stub.assert_no_pending_responses()
    assert len(rt_stub._queue) == 1  # runbooks never queried


def test_runbook_question_goes_to_runbooks_specialist(tools):
    tool_list, ce_stub, rt_stub = tools
    model = ScriptedModel()
    answer = str(agents.build_orchestrator(model, tool_list)("How do I restart the api service?"))
    assert [c[0] for c in model.calls] == ["ask_runbooks_agent", "search_runbooks"]
    assert RB_SRC in answer
    rt_stub.assert_no_pending_responses()
    assert len(ce_stub._queue) == 1


def test_specialists_only_get_their_tools(tools):
    tool_list, *_ = tools
    costs_agent = agents.build_costs_agent(ScriptedModel(), tool_list)
    rb_agent = agents.build_runbooks_agent(ScriptedModel(), tool_list)
    assert set(costs_agent.tool_names) == {"get_cost_by_service", "get_cost_anomalies"}
    assert set(rb_agent.tool_names) == {"search_runbooks"}


def test_prompts_enforce_rules():
    for p in (agents.COSTS_PROMPT, agents.RUNBOOKS_PROMPT, agents.ORCHESTRATOR_PROMPT):
        low = p.lower()
        assert "español" in low and "source" in low and "never" in low


def test_default_model_reads_env(monkeypatch):
    monkeypatch.setenv("MODEL_ID", "some.model-v1")
    assert agents.default_model().get_config()["model_id"] == "some.model-v1"
    monkeypatch.delenv("MODEL_ID")
    assert agents.default_model().get_config()["model_id"] == "us.anthropic.claude-haiku-4-5-20251001-v1:0"


def test_gateway_prefixed_tool_names_are_matched():
    """AgentCore Gateway publishes tools as <target>___<tool>; specialists must still find theirs."""
    from types import SimpleNamespace

    gw = [SimpleNamespace(tool_name=n) for n in ("costs___get_cost_by_service", "costs___get_cost_anomalies", "runbooks___search_runbooks")]
    assert {t.tool_name for t in agents._pick(gw, agents.COST_TOOLS)} == {"costs___get_cost_by_service", "costs___get_cost_anomalies"}
    assert {t.tool_name for t in agents._pick(gw, agents.RUNBOOK_TOOLS)} == {"runbooks___search_runbooks"}
