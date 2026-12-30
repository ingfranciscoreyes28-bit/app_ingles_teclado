import json
import logging
import re
from typing import List, Tuple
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

# Cadena de respaldo gratuita: cada familia de modelo en Google AI Studio tiene su propia cuota RPM.
# Si uno da 429 (rate limit), 503 o JSON invalido, salta al siguiente automaticamente sin mostrar error rojo.
GEMINI_FALLBACK_MODELS = [
    "gemini-flash-lite-latest",
    "gemini-2.5-flash-lite",
    "gemini-flash-latest",
    "gemini-2.5-flash",
]


def _build_prompt(text: str, source_lang: str, target_lang: str) -> str:
    src = LANG_NAMES.get(source_lang, source_lang)
    tgt = LANG_NAMES.get(target_lang, target_lang)
    return (
        f"You are a fast, natural real-time chat translator from {src} to {tgt}.\n"
        "Translate the user's message naturally for everyday messaging (WhatsApp/Instagram chat style).\n"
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
        self._client = httpx.AsyncClient(timeout=8.0)

    async def close(self) -> None:
        await self._client.aclose()

    async def translate(self, text: str, source_lang: str, target_lang: str) -> Tuple[str, List[WordPair]]:
        # Si solo contiene emojis, numeros o signos sin letras, no gastar llamada a la API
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

        # Primero intenta el modelo configurado, luego la cadena de respaldo
        models_to_try = [settings.gemini_model]
        for m in GEMINI_FALLBACK_MODELS:
            if m not in models_to_try:
                models_to_try.append(m)

        last_error: Exception | None = None
        for model_name in models_to_try:
            try:
                return await self._call_gemini_model(model_name, text, source_lang, target_lang)
            except Exception as exc:
                last_error = exc
                logger.warning("Modelo %s fallo (%s); probando respaldo...", model_name, exc)
                continue

        raise RuntimeError(f"Todos los modelos fallaron. Ultimo error: {last_error}")

    async def _call_gemini_model(
        self, model_name: str, text: str, source_lang: str, target_lang: str
    ) -> Tuple[str, List[WordPair]]:
        url = (
            f"https://generativelanguage.googleapis.com/v1beta/models/"
            f"{model_name}:generateContent"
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
            "temperature": 0.2,
            "response_format": {"type": "json_object"},
            "messages": [{"role": "user", "content": _build_prompt(text, source_lang, target_lang)}],
        }
        resp = await self._client.post(url, headers=headers, json=payload)
        resp.raise_for_status()
        raw_text = resp.json()["choices"][0]["message"]["content"]
        return _parse_json_response(raw_text, text)


translator = TranslatorService()
