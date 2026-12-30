import json
from typing import List, Tuple
import httpx

from .config import settings
from .models import WordPair

LANG_NAMES = {
    "es": "Spanish",
    "en": "English",
    "pt": "Portuguese",
    "fr": "French",
    "de": "German",
    "it": "Italian",
}


def _build_prompt(text: str, source_lang: str, target_lang: str) -> str:
    src = LANG_NAMES.get(source_lang, source_lang)
    tgt = LANG_NAMES.get(target_lang, target_lang)
    return (
        f"You are a fast, natural real-time chat translator from {src} to {tgt}.\n"
        "Translate the user's message naturally for everyday messaging (WhatsApp/chat style).\n"
        "Return ONLY valid JSON with this exact schema:\n"
        "{\n"
        '  "translated_text": "full natural translation",\n'
        '  "words": [\n'
        '    {"target": "word or short phrase from translated_text", "source": "matching word or meaning in source language"}\n'
        "  ]\n"
        "}\n"
        "Rules:\n"
        "- Keep 'words' in the exact order they appear in 'translated_text'.\n"
        "- Every meaningful word or short phrasal verb in 'translated_text' must have an entry in 'words'.\n"
        "- Do not include markdown fences or extra commentary.\n\n"
        f"Message: {text}"
    )


def _parse_json_response(raw_text: str) -> Tuple[str, List[WordPair]]:
    cleaned = raw_text.strip()
    if cleaned.startswith("```"):
        lines = cleaned.splitlines()
        cleaned = "\n".join(lines[1:-1] if lines[-1].strip() == "```" else lines[1:]).strip()
    data = json.loads(cleaned)
    translated = str(data.get("translated_text", "")).strip()
    raw_words = data.get("words", [])
    words: List[WordPair] = []
    if isinstance(raw_words, list):
        for item in raw_words:
            if isinstance(item, dict) and item.get("target") and item.get("source"):
                words.append(
                    WordPair(
                        source=str(item["source"]).strip(),
                        target=str(item["target"]).strip(),
                    )
                )
    return translated, words


class TranslatorService:
    def __init__(self) -> None:
        self._client = httpx.AsyncClient(timeout=12.0)

    async def close(self) -> None:
        await self._client.aclose()

    async def translate(self, text: str, source_lang: str, target_lang: str) -> Tuple[str, List[WordPair]]:
        if settings.translation_provider.lower() == "groq" and settings.groq_api_key:
            return await self._translate_groq(text, source_lang, target_lang)
        return await self._translate_gemini(text, source_lang, target_lang)

    async def _translate_gemini(self, text: str, source_lang: str, target_lang: str) -> Tuple[str, List[WordPair]]:
        if not settings.gemini_api_key:
            raise RuntimeError("GEMINI_API_KEY no esta configurada en el archivo .env")

        url = (
            f"https://generativelanguage.googleapis.com/v1beta/models/"
            f"{settings.gemini_model}:generateContent"
        )
        payload = {
            "contents": [{"parts": [{"text": _build_prompt(text, source_lang, target_lang)}]}],
            "generationConfig": {
                "temperature": 0.2,
                "responseMimeType": "application/json",
            },
        }
        resp = await self._client.post(url, params={"key": settings.gemini_api_key}, json=payload)
        resp.raise_for_status()
        data = resp.json()
        raw_text = data["candidates"][0]["content"]["parts"][0]["text"]
        return _parse_json_response(raw_text)

    async def _translate_groq(self, text: str, source_lang: str, target_lang: str) -> Tuple[str, List[WordPair]]:
        url = "https://api.groq.com/openai/v1/chat/completions"
        headers = {
            "Authorization": f"Bearer {settings.groq_api_key}",
            "Content-Type": "application/json",
        }
        payload = {
            "model": settings.groq_model,
            "temperature": 0.2,
            "response_format": {"type": "json_object"},
            "messages": [{"role": "user", "content": _build_prompt(text, source_lang, target_lang)}],
        }
        resp = await self._client.post(url, headers=headers, json=payload)
        resp.raise_for_status()
        raw_text = resp.json()["choices"][0]["message"]["content"]
        return _parse_json_response(raw_text)


translator = TranslatorService()
