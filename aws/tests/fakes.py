"""Scripted fake Strands model: deterministic routing, no network."""
import json
from collections.abc import AsyncIterable
from typing import Any

from strands.models import Model


def _last_text(messages) -> str:
    return " ".join(b["text"] for b in messages[-1]["content"] if "text" in b)


def _tool_results(messages) -> str | None:
    blocks = [b["toolResult"] for b in messages[-1]["content"] if "toolResult" in b]
    return " ".join(json.dumps(b["content"]) for b in blocks) if blocks else None


class ScriptedModel(Model):
    """Routes by keyword on the available tool names; answers with the tool output."""

    def __init__(self):
        self.calls: list[tuple[str, str]] = []  # (tool_name, query) in call order
        self.config: dict = {}

    def update_config(self, **cfg):
        self.config.update(cfg)

    def get_config(self):
        return self.config

    async def structured_output(self, *a, **k):  # pragma: no cover
        raise NotImplementedError
        yield

    def _decide(self, messages, names: set[str]):
        text = _last_text(messages).lower()
        done = _tool_results(messages)
        if done is not None:
            return ("text", f"Resultado: {done}")
        if "ask_costs_agent" in names or "ask_runbooks_agent" in names:
            if any(w in text for w in ("cost", "factura", "gasto", "bill")) and "ask_costs_agent" in names:
                return ("tool", "ask_costs_agent", {"query": text})
            if "ask_runbooks_agent" in names:
                return ("tool", "ask_runbooks_agent", {"query": text})
        if "get_cost_by_service" in names:
            return ("tool", "get_cost_by_service", {"start": "2026-12-01", "end": "2026-12-02"})
        if "search_runbooks" in names:
            return ("tool", "search_runbooks", {"query": text, "top_k": 2})
        return ("text", "sin herramientas")

    async def stream(self, messages, tool_specs=None, system_prompt=None, **kwargs: Any) -> AsyncIterable[dict]:
        names = {t["name"] for t in tool_specs or []}
        decision = self._decide(messages, names)
        yield {"messageStart": {"role": "assistant"}}
        if decision[0] == "tool":
            _, name, args = decision
            self.calls.append((name, json.dumps(args)))
            yield {"contentBlockStart": {"start": {"toolUse": {"toolUseId": f"t{len(self.calls)}", "name": name}}}}
            yield {"contentBlockDelta": {"delta": {"toolUse": {"input": json.dumps(args)}}}}
            yield {"contentBlockStop": {}}
            yield {"messageStop": {"stopReason": "tool_use"}}
        else:
            yield {"contentBlockStart": {"start": {}}}
            yield {"contentBlockDelta": {"delta": {"text": decision[1]}}}
            yield {"contentBlockStop": {}}
            yield {"messageStop": {"stopReason": "end_turn"}}
        yield {"metadata": {"usage": {"inputTokens": 0, "outputTokens": 0, "totalTokens": 0}, "metrics": {"latencyMs": 0}}}
