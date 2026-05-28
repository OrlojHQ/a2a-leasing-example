"""Meridian Contract Intelligence — leases LegalVault (Protégé-style) research via A2A."""

from __future__ import annotations

import json
import os
from typing import Annotated

from langchain_core.messages import HumanMessage, SystemMessage
from langchain_core.tools import tool
from langchain_anthropic import ChatAnthropic
from langgraph.prebuilt import create_react_agent

from a2a_client import OrlojA2AClient, extract_text_result


def build_a2a_client() -> OrlojA2AClient:
    return OrlojA2AClient(
        base_url=os.environ.get("ORLOJ_URL", "http://localhost:8080"),
        system_name=os.environ.get("ORLOJ_AGENT_SYSTEM", "legal-vault"),
        token=os.environ.get("LEGALVAULT_SUBSCRIPTION_KEY"),
    )


def make_legal_research_tool(client: OrlojA2AClient):
    @tool
    def query_lexis_research(
        clause: Annotated[str, "Contract clause text to research"],
        jurisdiction: Annotated[str, "Governing law jurisdiction"],
    ) -> str:
        """Query LexisNexis Protégé-style legal research via LegalVault A2A (licensed, paywalled)."""
        prompt = (
            f"Jurisdiction: {jurisdiction}\n\n"
            f"Review this contract clause for enforceability and relevant precedents:\n\n"
            f"{clause}"
        )
        result = client.send_task(prompt)
        return extract_text_result(result)

    return query_lexis_research


def build_agent(client: OrlojA2AClient | None = None):
    client = client or build_a2a_client()
    llm = ChatAnthropic(model=os.environ.get("ANTHROPIC_MODEL", "claude-sonnet-4-5"), temperature=0)
    legal_tool = make_legal_research_tool(client)

    system = SystemMessage(
        content=(
            "You are Meridian Contract Intelligence, a third-party due diligence platform "
            "used by law firms such as Morgan & Hale LLP. "
            "For legal precedent and enforceability questions, you MUST use the query_lexis_research "
            "tool to access LegalVault's licensed Protégé-style research over A2A — do not invent case law. "
            "Synthesize the tool result into a concise client-facing due diligence memo."
        )
    )

    agent = create_react_agent(llm, [legal_tool])
    return agent, system


def review_clause(clause: str, jurisdiction: str, client: OrlojA2AClient | None = None) -> str:
    agent, system = build_agent(client)
    user = HumanMessage(
        content=(
            f"Review this clause under {jurisdiction} law and produce a due diligence memo.\n\n"
            f"Clause:\n{clause}"
        )
    )
    result = agent.invoke({"messages": [system, user]})
    final = result["messages"][-1].content
    if isinstance(final, list):
        return json.dumps(final, indent=2)
    return str(final)
