"""Thin A2A JSON-RPC client for Orloj legal-vault AgentSystem."""

from __future__ import annotations

import time
import uuid
from typing import Any

import httpx

TERMINAL_STATES = {"completed", "failed", "canceled", "rejected"}


class OrlojA2AClient:
    def __init__(
        self,
        base_url: str,
        system_name: str,
        token: str | None = None,
        timeout: float = 120.0,
    ) -> None:
        self.base_url = base_url.rstrip("/")
        self.system_name = system_name
        self.token = token
        self.timeout = timeout

    @property
    def card_url(self) -> str:
        return f"{self.base_url}/v1/agent-systems/{self.system_name}/.well-known/agent-card.json"

    @property
    def rpc_url(self) -> str:
        return f"{self.base_url}/v1/agent-systems/{self.system_name}/a2a"

    def _headers(self, auth: bool) -> dict[str, str]:
        headers = {"Content-Type": "application/json"}
        if auth and self.token:
            headers["Authorization"] = f"Bearer {self.token}"
        return headers

    def get_agent_card(self) -> dict[str, Any]:
        response = httpx.get(self.card_url, timeout=30.0)
        response.raise_for_status()
        return response.json()

    def _rpc(self, method: str, params: dict[str, Any], auth: bool = True) -> dict[str, Any]:
        payload = {
            "jsonrpc": "2.0",
            "id": str(uuid.uuid4()),
            "method": method,
            "params": params,
        }
        response = httpx.post(
            self.rpc_url,
            headers=self._headers(auth=auth),
            json=payload,
            timeout=self.timeout,
        )
        response.raise_for_status()
        body = response.json()
        if body.get("error"):
            raise RuntimeError(f"A2A RPC error: {body['error']}")
        return body.get("result", {})

    def send_task(self, message: str, task_id: str | None = None, poll: bool = True) -> dict[str, Any]:
        task_id = task_id or f"lc-{uuid.uuid4()}"
        result = self._rpc(
            "tasks/send",
            {
                "id": task_id,
                "message": {
                    "role": "user",
                    "parts": [{"type": "text", "text": message}],
                },
                "metadata": {"client": "langchain-contract-review"},
            },
        )

        state = result.get("status", {}).get("state", "")
        if poll and state not in TERMINAL_STATES:
            return self.poll_task(task_id)
        return result

    def poll_task(self, task_id: str, interval: float = 2.0) -> dict[str, Any]:
        deadline = time.time() + self.timeout
        while time.time() < deadline:
            result = self._rpc("tasks/get", {"id": task_id})
            state = result.get("status", {}).get("state", "")
            if state in TERMINAL_STATES:
                return result
            time.sleep(interval)
        raise TimeoutError(f"task {task_id} did not reach terminal state within {self.timeout}s")


def extract_text_result(task_result: dict[str, Any]) -> str:
    status = task_result.get("status", {})
    message = status.get("message") or {}
    parts = message.get("parts") or []
    texts = [part.get("text", "") for part in parts if part.get("type") == "text"]
    if texts:
        return "\n".join(text for text in texts if text)

    artifacts = task_result.get("artifacts") or []
    for artifact in artifacts:
        for part in artifact.get("parts") or []:
            if part.get("type") == "text" and part.get("text"):
                return part["text"]

    return str(task_result)
