import re
from dataclasses import dataclass
from typing import Protocol

import httpx

from app.config import get_settings


def redact_sensitive_text(text: str) -> str:
    """Strip Bangladesh phone numbers, NID numbers, emails, and exact GPS coords before LLM calls."""
    redacted = re.sub(r"(?:\+?8801\d{9}|01\d{9})", "[PHONE]", text)
    redacted = re.sub(r"\b\d{10}\b|\b\d{13}\b|\b\d{17}\b", "[ID]", redacted)
    redacted = re.sub(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}", "[EMAIL]", redacted)
    redacted = re.sub(r"-?\d{1,3}\.\d{4,}", "[COORD]", redacted)
    return redacted


@dataclass
class AiCompletion:
    text: str
    provider: str


class AiProviderAdapter(Protocol):
    name: str
    async def complete(self, *, system_prompt: str, user_prompt: str) -> str | None: ...


class GeminiAdapter:
    name = "gemini"

    async def complete(self, *, system_prompt: str, user_prompt: str) -> str | None:
        key = get_settings().gemini_api_key.strip()
        if not key:
            return None
        url = (
            "https://generativelanguage.googleapis.com/v1beta/models/"
            f"gemini-2.0-flash:generateContent?key={key}"
        )
        payload = {
            "system_instruction": {"parts": [{"text": system_prompt}]},
            "contents": [{"role": "user", "parts": [{"text": user_prompt}]}],
            "generationConfig": {"temperature": 0.2, "maxOutputTokens": 400},
        }
        async with httpx.AsyncClient(timeout=12.0) as client:
            resp = await client.post(url, json=payload)
            if resp.status_code != 200:
                return None
            data = resp.json()
            candidates = data.get("candidates") or []
            if not candidates:
                return None
            parts = (candidates[0].get("content") or {}).get("parts") or []
            return parts[0].get("text") if parts else None


class OpenAiCompatibleAdapter:
    def __init__(self, *, name: str, url: str, model: str, api_key: str) -> None:
        self.name = name
        self.url = url
        self.model = model
        self.api_key = api_key

    async def complete(self, *, system_prompt: str, user_prompt: str) -> str | None:
        if not self.api_key:
            return None
        async with httpx.AsyncClient(timeout=12.0) as client:
            resp = await client.post(
                self.url,
                headers={"Authorization": f"Bearer {self.api_key}"},
                json={
                    "model": self.model,
                    "temperature": 0.2,
                    "max_tokens": 400,
                    "messages": [
                        {"role": "system", "content": system_prompt},
                        {"role": "user", "content": user_prompt},
                    ],
                },
            )
            if resp.status_code != 200:
                return None
            choices = resp.json().get("choices") or []
            if not choices:
                return None
            return (choices[0].get("message") or {}).get("content")


class AiProviderRouter:
    """Configurable fallback router across Gemini -> Groq -> OpenRouter -> Offline KB."""

    def __init__(self, adapters: list[AiProviderAdapter] | None = None) -> None:
        if adapters is not None:
            self.adapters = adapters
        else:
            settings = get_settings()
            available: dict[str, AiProviderAdapter] = {
                "gemini": GeminiAdapter(),
                "groq": OpenAiCompatibleAdapter(
                    name="groq",
                    url="https://api.groq.com/openai/v1/chat/completions",
                    model="llama-3.1-8b-instant",
                    api_key=settings.groq_api_key.strip(),
                ),
                "openrouter": OpenAiCompatibleAdapter(
                    name="openrouter",
                    url="https://openrouter.ai/api/v1/chat/completions",
                    model="meta-llama/llama-3.1-8b-instruct:free",
                    api_key=settings.openrouter_api_key.strip(),
                ),
            }
            order = [p.strip().lower() for p in settings.ai_provider_order.split(",") if p.strip()]
            self.adapters = [available[p] for p in order if p in available]

    async def generate(self, *, system_prompt: str, user_prompt: str) -> AiCompletion | None:
        safe_prompt = redact_sensitive_text(user_prompt)
        for adapter in self.adapters:
            try:
                text = await adapter.complete(system_prompt=system_prompt, user_prompt=safe_prompt)
                if text and text.strip():
                    return AiCompletion(text=text.strip(), provider=adapter.name)
            except Exception:
                continue
        return None
