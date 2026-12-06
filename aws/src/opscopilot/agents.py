"""Orchestrator + specialist agents (agents-as-tools). Read-only MVP: no write actions (ADR-0003)."""
import os

from strands import Agent, tool
from strands.models import BedrockModel

DEFAULT_MODEL_ID = "us.anthropic.claude-haiku-4-5-20251001-v1:0"
COST_TOOLS = {"get_cost_by_service", "get_cost_anomalies"}
RUNBOOK_TOOLS = {"search_runbooks"}

_RULES = """
Reglas:
- Responde en español por defecto.
- Cita siempre el campo `source` que devuelve cada herramienta junto a cada dato que uses.
- Never inventes números ni hechos: usa solo lo que devuelven las herramientas.
- Never propongas ni ejecutes acciones de escritura o cambios en AWS: en el MVP solo se lee.
- Si faltan datos o una herramienta falla, dilo explícitamente.
"""

COSTS_PROMPT = "Eres el agente de costos de AWS (FinOps). Usa las herramientas de Cost Explorer." + _RULES
RUNBOOKS_PROMPT = "Eres el agente de runbooks de AWS (SRE). Busca en la base de conocimiento de runbooks." + _RULES
ORCHESTRATOR_PROMPT = (
    "Eres el orquestador de AWS Ops Copilot. Delega en el especialista adecuado: "
    "ask_costs_agent para costos y facturación, ask_runbooks_agent para procedimientos y runbooks. "
    "Conserva las citas (`source`) de los especialistas en tu respuesta final." + _RULES
)


def default_model() -> BedrockModel:
    return BedrockModel(model_id=os.environ.get("MODEL_ID", DEFAULT_MODEL_ID))


def _pick(tools, names: set[str]) -> list:
    # AgentCore Gateway names tools "<target>___<tool>"; the local MCP server uses the bare name.
    return [t for t in tools if (getattr(t, "tool_name", None) or "").split("___")[-1] in names]


def build_costs_agent(model, tools) -> Agent:
    return Agent(model=model, system_prompt=COSTS_PROMPT, tools=_pick(tools, COST_TOOLS), callback_handler=None)


def build_runbooks_agent(model, tools) -> Agent:
    return Agent(model=model, system_prompt=RUNBOOKS_PROMPT, tools=_pick(tools, RUNBOOK_TOOLS), callback_handler=None)


def build_orchestrator(model, tools) -> Agent:
    """`tools` is the full tool list (e.g. from the MCP server); each specialist gets only its own."""

    @tool
    def ask_costs_agent(query: str) -> str:
        """Ask the AWS costs specialist (Cost Explorer, anomalies). Use for spend and billing questions."""
        return str(build_costs_agent(model, tools)(query))

    @tool
    def ask_runbooks_agent(query: str) -> str:
        """Ask the runbooks specialist (knowledge base search). Use for procedures and how-to questions."""
        return str(build_runbooks_agent(model, tools)(query))

    return Agent(
        model=model,
        system_prompt=ORCHESTRATOR_PROMPT,
        tools=[ask_costs_agent, ask_runbooks_agent],
        callback_handler=None,
    )
