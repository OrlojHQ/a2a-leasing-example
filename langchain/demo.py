#!/usr/bin/env python3
"""CLI demo: Meridian Contract Intelligence leasing LegalVault research via A2A."""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

from dotenv import load_dotenv

from a2a_client import OrlojA2AClient, extract_text_result
from contract_review_agent import review_clause

SCENARIO_PREAMBLE = """
=== Scenario: Morgan & Hale LLP × Meridian Contract Intelligence ===
M&A due diligence on a SaaS vendor agreement (Delaware governing law).
Meridian embeds licensed LegalVault research (LexisNexis Protégé-style mock) via A2A.
Not affiliated with LexisNexis — fictional demo data only.
""".strip()


def main() -> int:
    load_dotenv()

    parser = argparse.ArgumentParser(
        description="Meridian Contract Intelligence → LegalVault A2A legal research demo"
    )
    parser.add_argument("--jurisdiction", default="Delaware", help="Governing law jurisdiction")
    parser.add_argument("--clause", help="Clause text (or use --clause-file)")
    parser.add_argument("--clause-file", type=Path, help="Path to contract clause file")
    parser.add_argument("--discover-only", action="store_true", help="Only fetch Agent Card")
    parser.add_argument("--direct-a2a", action="store_true", help="Call A2A directly without LangChain orchestration")
    parser.add_argument("--no-preamble", action="store_true", help="Skip scenario preamble")
    args = parser.parse_args()

    if not args.no_preamble:
        print(SCENARIO_PREAMBLE)
        print()

    client = OrlojA2AClient(
        base_url=os.environ.get("ORLOJ_URL", "http://localhost:8080"),
        system_name=os.environ.get("ORLOJ_AGENT_SYSTEM", "legal-vault"),
        token=os.environ.get("LEGALVAULT_SUBSCRIPTION_KEY"),
    )

    print("=== Agent Card (public discovery) ===")
    card = client.get_agent_card()
    print(json.dumps(card, indent=2))

    if args.discover_only:
        return 0

    if not os.environ.get("LEGALVAULT_SUBSCRIPTION_KEY"):
        print("\nNote: LEGALVAULT_SUBSCRIPTION_KEY not set — A2A invoke runs without auth (localhost default).", file=sys.stderr)

    clause = args.clause
    if args.clause_file:
        clause = args.clause_file.read_text()
    if not clause:
        default = Path(__file__).parent / "sample-contract.txt"
        clause = default.read_text()

    if args.direct_a2a:
        print("\n=== Direct A2A invoke (Meridian subscription) ===")
        prompt = f"Jurisdiction: {args.jurisdiction}\n\nClause:\n{clause}"
        result = client.send_task(prompt)
        print(extract_text_result(result))
        return 0

    if not os.environ.get("ANTHROPIC_API_KEY"):
        print("\nERROR: ANTHROPIC_API_KEY is required for LangChain orchestration.", file=sys.stderr)
        return 1

    print("\n=== Meridian contract review (via A2A research tool) ===")
    memo = review_clause(clause, args.jurisdiction, client=client)
    print(memo)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
