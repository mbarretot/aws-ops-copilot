"""AWS Lambda entrypoints for the AgentCore Gateway targets (read-only tools, ADR-0003).

Gateway contract (AgentCore devguide, "Lambda function targets"): `event` is the map of tool
arguments; the tool name arrives in `context.client_context.custom["bedrockAgentCoreToolName"]`
as `<target_name>___<tool_name>`. Only pure-Python modules plus boto3 are imported here.
"""
from .tools.costs import get_cost_anomalies, get_cost_by_service
from .tools.runbooks import ToolError, search_runbooks

COSTS_TOOLS = {"get_cost_by_service": get_cost_by_service, "get_cost_anomalies": get_cost_anomalies}
RUNBOOKS_TOOLS = {"search_runbooks": search_runbooks}

_DELIMITER = "___"


def _tool_name(context) -> str:
    custom = getattr(getattr(context, "client_context", None), "custom", None) or {}
    full = custom.get("bedrockAgentCoreToolName") or ""
    return full.split(_DELIMITER, 1)[1] if _DELIMITER in full else ""


def _dispatch(tools: dict, event, context) -> dict:
    fn = tools.get(_tool_name(context))
    if fn is None:
        return {"error": "unknown tool"}
    try:
        return fn(**(event or {}))
    except (ValueError, ToolError) as err:  # messages are written to be safe to show (no account ids)
        return {"error": str(err)}
    except TypeError:
        return {"error": "invalid arguments"}
    except Exception:  # never leak raw exception text (it can carry ARNs or account ids)
        return {"error": "internal error"}


def costs_handler(event, context) -> dict:
    return _dispatch(COSTS_TOOLS, event, context)


def runbooks_handler(event, context) -> dict:
    return _dispatch(RUNBOOKS_TOOLS, event, context)
