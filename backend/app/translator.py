import json
import logging
import re
from typing import Dict, List, Optional, Tuple
import httpx

from .config import settings
from .models import WordPair

logger = logging.getLogger("keyla.translator")

LANG_NAMES = {
    "es": "Spanish",
    "en": "English",
    "pt": "Portuguese",
    "fr": "French",
    "de": "German",
    "it": "Italian",
}

# Cadena de modelos verificados con thinking minimo (respuestas rapidas ~0.6-1.5s sin timeouts)
GEMINI_MODEL_CHAIN: List[Tuple[str, Optional[Dict[str, object]]]] = [
    ("gemini-3.1-flash-lite", {"thinkingLevel": "MINIMAL"}),
    ("gemini-flash-lite-latest", {"thinkingLevel": "MINIMAL"}),
    ("gemini-flash-latest", {"thinkingLevel": "LOW"}),
]


def _build_prompt(text: str, source_lang: str, target_lang: str) -> str:
    src = LANG_NAMES.get(source_lang, source_lang)
    tgt = LANG_NAMES.get(target_lang, target_lang)
    return (
        f"Translate this casual chat message from {src} to {tgt}.\n"
        'Return ONLY JSON: {"translated_text":"...","words":[{"target":"word/phrase in translation","source":"matching meaning in source"}]}\n'
        "Keep 'words' in exact order of 'translated_text'. No markdown.\n"
        f"Text: {text}"
    )


def _extract_json_object(raw_text: str) -> dict:
    cleaned = raw_text.strip()
    if cleaned.startswith("```"):
        lines = cleaned.splitlines()
        cleaned = "\n".join(lines[1:-1] if lines and lines[-1].strip() == "```" else lines[1:]).strip()
    try:
        return json.loads(cleaned)
    except json.JSONDecodeError:
        match = re.search(r"\{.*\}", cleaned, flags=re.DOTALL)
        if match:
            return json.loads(match.group(0))
        raise


def _parse_json_response(raw_text: str, original_text: str) -> Tuple[str, List[WordPair]]:
    data = _extract_json_object(raw_text)
    translated = str(data.get("translated_text", "")).strip()
    if not translated:
        translated = original_text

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
    if not words and translated:
        words = [WordPair(source=original_text, target=translated)]
    return translated, words


class TranslatorService:
    def __init__(self) -> None:
        self._client = httpx.AsyncClient(timeout=7.0)

    async def close(self) -> None:
        await self._client.aclose()

    async def translate(self, text: str, source_lang: str, target_lang: str) -> Tuple[str, List[WordPair]]:
        if not any(ch.isalpha() for ch in text):
            return text, [WordPair(source=text, target=text)]

        if settings.translation_provider.lower() == "groq" and settings.groq_api_key:
            return await self._translate_groq(text, source_lang, target_lang)
        return await self._translate_gemini_with_fallback(text, source_lang, target_lang)

    async def _translate_gemini_with_fallback(
        self, text: str, source_lang: str, target_lang: str
    ) -> Tuple[str, List[WordPair]]:
        if not settings.gemini_api_key:
            raise RuntimeError("GEMINI_API_KEY no esta configurada en el archivo .env")

        last_error: Optional[Exception] = None
        for model_name, thinking_cfg in GEMINI_MODEL_CHAIN:
            try:
                return await self._call_gemini_model(model_name, thinking_cfg, text, source_lang, target_lang)
            except Exception as exc:
                last_error = exc
                logger.warning(
                    "Modelo %s fallo (%s: %s); probando respaldo...",
                    model_name,
                    type(exc).__name__,
                    exc,
                )
                continue

        raise RuntimeError(f"Todos los modelos fallaron. Ultimo error: {type(last_error).__name__}: {last_error}")

    async def _call_gemini_model(
        self,
        model_name: str,
        thinking_cfg: Optional[Dict[str, object]],
        text: str,
        source_lang: str,
        target_lang: str,
    ) -> Tuple[str, List[WordPair]]:
        url = (
            f"https://generativelanguage.googleapis.com/v1beta/models/"
            f"{model_name}:generateContent"
        )
        gen_config: Dict[str, object] = {
            "temperature": 0.1,
            "responseMimeType": "application/json",
        }
        if thinking_cfg:
            gen_config["thinkingConfig"] = thinking_cfg

        payload = {
            "contents": [{"parts": [{"text": _build_prompt(text, source_lang, target_lang)}]}],
            "generationConfig": gen_config,
        }
        resp = await self._client.post(url, params={"key": settings.gemini_api_key}, json=payload)
        resp.raise_for_status()
        data = resp.json()
        candidates = data.get("candidates") or []
        if not candidates:
            raise RuntimeError("Respuesta vacia de Gemini (sin candidates)")
        parts = candidates[0].get("content", {}).get("parts") or []
        if not parts or "text" not in parts[0]:
            raise RuntimeError("Respuesta vacia de Gemini (sin text)")
        return _parse_json_response(parts[0]["text"], text)

    async def _translate_groq(self, text: str, source_lang: str, target_lang: str) -> Tuple[str, List[WordPair]]:
        url = "https://api.groq.com/openai/v1/chat/completions"
        headers = {
            "Authorization": f"Bearer {settings.groq_api_key}",
            "Content-Type": "application/json",
        }
        payload = {
            "model": settings.groq_model,
            "temperature": 0.1,
            "response_format": {"type": "json_object"},
            "messages": [{"role": "user", "content": _build_prompt(text, source_lang, target_lang)}],
        }
        resp = await self._client.post(url, headers=headers, json=payload)
        resp.raise_for_status()
        raw_text = resp.json()["choices"][0]["message"]["content"]
        return _parse_json_response(raw_text, text)


translator = TranslatorService()
