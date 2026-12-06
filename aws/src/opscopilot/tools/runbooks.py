"""Read-only runbook search over a Bedrock Knowledge Base."""
import os

from ._common import ToolError, make_client, safe_call

MAX_QUERY_CHARS = 1000

__all__ = ["ToolError", "search_runbooks"]


def _runtime():
    return make_client("bedrock-agent-runtime")


def search_runbooks(query: str, top_k: int = 5) -> dict:
    """Search the runbook knowledge base.

    Args:
        query: natural-language question or symptom (1..1000 chars).
        top_k: number of passages to return, 1..10.
    Returns passages with `text`, `score` and `source` (S3 URI to cite).
    """
    if not isinstance(query, str) or not query.strip() or len(query) > MAX_QUERY_CHARS:
        raise ValueError(f"query must be a non-empty string of at most {MAX_QUERY_CHARS} chars")
    if not isinstance(top_k, int) or isinstance(top_k, bool) or not 1 <= top_k <= 10:
        raise ValueError("top_k must be an integer between 1 and 10")
    kb_id = os.environ.get("KNOWLEDGE_BASE_ID")
    if not kb_id:
        raise ToolError("KNOWLEDGE_BASE_ID is not set")
    resp = safe_call(
        _runtime().retrieve,
        knowledgeBaseId=kb_id,
        retrievalQuery={"text": query},
        retrievalConfiguration={"vectorSearchConfiguration": {"numberOfResults": top_k}},
    )
    passages = [
        {
            "text": r["content"]["text"],
            "score": r.get("score"),
            "source": r.get("location", {}).get("s3Location", {}).get("uri", "unknown"),
        }
        for r in resp.get("retrievalResults", [])
    ]
    out = {"passages": passages, "source": f"bedrock-knowledge-base:{kb_id}"}
    if not passages:
        out["note"] = "no runbook passages found"
    return out
