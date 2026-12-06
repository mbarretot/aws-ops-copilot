import pytest

from opscopilot.tools import runbooks


@pytest.fixture
def agent_rt(stubbed_client, monkeypatch):
    monkeypatch.setenv("KNOWLEDGE_BASE_ID", "KB12345678")
    client, stub = stubbed_client("bedrock-agent-runtime")
    monkeypatch.setattr(runbooks, "_runtime", lambda: client)
    with stub:
        yield stub
    stub.assert_no_pending_responses()


def test_search_ok(agent_rt):
    agent_rt.add_response(
        "retrieve",
        {
            "retrievalResults": [
                {
                    "content": {"text": "Restart the service with ..."},
                    "score": 0.83,
                    "location": {"type": "S3", "s3Location": {"uri": "s3://bucket/runbooks/restart.md"}},
                },
                {"content": {"text": "no location"}, "score": 0.5},
            ]
        },
        {
            "knowledgeBaseId": "KB12345678",
            "retrievalQuery": {"text": "api down"},
            "retrievalConfiguration": {"vectorSearchConfiguration": {"numberOfResults": 2}},
        },
    )
    out = runbooks.search_runbooks("api down", top_k=2)
    assert out["passages"][0] == {
        "text": "Restart the service with ...",
        "score": 0.83,
        "source": "s3://bucket/runbooks/restart.md",
    }
    assert out["passages"][1]["source"] == "unknown"
    assert out["source"] == "bedrock-knowledge-base:KB12345678"


def test_search_no_results(agent_rt):
    agent_rt.add_response("retrieve", {"retrievalResults": []})
    out = runbooks.search_runbooks("nothing")
    assert out["passages"] == [] and "no runbook" in out["note"]


def test_missing_kb_env(monkeypatch):
    monkeypatch.delenv("KNOWLEDGE_BASE_ID", raising=False)
    with pytest.raises(runbooks.ToolError, match="KNOWLEDGE_BASE_ID"):
        runbooks.search_runbooks("x")


@pytest.mark.parametrize("query,top_k", [("", 5), ("   ", 5), (None, 5), ("x" * 1001, 5), ("x", 0), ("x", 11), ("x", "3")])
def test_bad_input(monkeypatch, query, top_k):
    monkeypatch.setenv("KNOWLEDGE_BASE_ID", "KB12345678")
    with pytest.raises(ValueError):
        runbooks.search_runbooks(query, top_k)


def test_aws_error_is_safe(agent_rt):
    agent_rt.add_client_error("retrieve", "ResourceNotFoundException", "arn:aws:bedrock:us-east-1:123456789012:kb/x")
    with pytest.raises(runbooks.ToolError) as exc:
        runbooks.search_runbooks("x")
    assert "123456789012" not in str(exc.value)
