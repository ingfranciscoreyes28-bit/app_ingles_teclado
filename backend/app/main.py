import hashlib
import logging
from collections import OrderedDict
from contextlib import asynccontextmanager
from pathlib import Path
from typing import List, Tuple

from fastapi import Depends, FastAPI, Header, HTTPException, status
from fastapi.responses import FileResponse

from .config import settings
from .models import (
    ReviewWordRequest,
    SavedWord,
    SaveWordRequest,
    TranslateRequest,
    TranslateResponse,
    UserSettingsModel,
    WordPair,
)
from .supabase_client import supabase_db
from .translator import translator

logger = logging.getLogger("keyla.api")

# Cache LRU liviana en memoria (max 400 frases -> <1 MB RAM) para respuestas en <1ms
_MEMORY_CACHE: "OrderedDict[str, Tuple[str, List[WordPair]]]" = OrderedDict()
_MEMORY_CACHE_MAX = 400


def _mem_cache_get(key: str):
    val = _MEMORY_CACHE.get(key)
    if val is not None:
        _MEMORY_CACHE.move_to_end(key)
    return val


def _mem_cache_set(key: str, translated: str, words: List[WordPair]) -> None:
    _MEMORY_CACHE[key] = (translated, words)
    _MEMORY_CACHE.move_to_end(key)
    while len(_MEMORY_CACHE) > _MEMORY_CACHE_MAX:
        _MEMORY_CACHE.popitem(last=False)


@asynccontextmanager
async def lifespan(_: FastAPI):
    yield
    await translator.close()
    await supabase_db.close()


app = FastAPI(title="Keyla Clone Backend", version="1.0.0", lifespan=lifespan)


async def verify_token(x_api_token: str = Header(default="")) -> None:
    if settings.app_api_token and x_api_token != settings.app_api_token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token invalido",
        )


def _make_cache_key(text: str, source_lang: str, target_lang: str) -> str:
    normalized = f"{source_lang}:{target_lang}:{' '.join(text.strip().lower().split())}"
    return hashlib.sha256(normalized.encode("utf-8")).hexdigest()


DEMO_HTML = Path(__file__).parent / "static" / "demo.html"


@app.get("/", include_in_schema=False)
async def demo_page():
    return FileResponse(DEMO_HTML)


@app.get("/health")
async def health():
    return {
        "status": "ok",
        "provider": settings.translation_provider,
        "supabase_configured": supabase_db.enabled,
    }


@app.get("/settings", response_model=UserSettingsModel, dependencies=[Depends(verify_token)])
async def get_settings():
    return await supabase_db.get_settings()


@app.put("/settings", response_model=UserSettingsModel, dependencies=[Depends(verify_token)])
async def update_settings(payload: UserSettingsModel):
    return await supabase_db.update_settings(payload)


@app.post("/translate", response_model=TranslateResponse, dependencies=[Depends(verify_token)])
async def translate_text(req: TranslateRequest):
    clean_text = req.text.strip()
    if not clean_text:
        raise HTTPException(status_code=400, detail="Texto vacio")

    # Si el teclado no mando idiomas explicitos, leemos los ajustes compartidos en Supabase
    src_lang = req.source_lang
    tgt_lang = req.target_lang
    if not src_lang or not tgt_lang:
        current_settings = await supabase_db.get_settings()
        src_lang = src_lang or current_settings.source_lang
        tgt_lang = tgt_lang or current_settings.target_lang

    cache_key = _make_cache_key(clean_text, src_lang, tgt_lang)

    mem_hit = _mem_cache_get(cache_key)
    if mem_hit is not None:
        return TranslateResponse(
            source_text=clean_text,
            translated_text=mem_hit[0],
            source_lang=src_lang,
            target_lang=tgt_lang,
            words=mem_hit[1],
            cached=True,
        )

    cached = await supabase_db.get_cached_translation(cache_key)
    if cached:
        words = [WordPair(**w) for w in cached.get("words", []) if isinstance(w, dict)]
        _mem_cache_set(cache_key, cached["translated_text"], words)
        return TranslateResponse(
            source_text=clean_text,
            translated_text=cached["translated_text"],
            source_lang=src_lang,
            target_lang=tgt_lang,
            words=words,
            cached=True,
        )

    try:
        translated_text, words = await translator.translate(clean_text, src_lang, tgt_lang)
    except Exception as exc:
        logger.exception("Error traduciendo '%s': %s", clean_text[:60], exc)
        raise HTTPException(status_code=502, detail=f"Error traduciendo: {exc}") from exc

    _mem_cache_set(cache_key, translated_text, words)
    await supabase_db.save_cached_translation(
        cache_key=cache_key,
        source_text=clean_text,
        source_lang=src_lang,
        target_lang=tgt_lang,
        translated_text=translated_text,
        words=words,
    )

    return TranslateResponse(
        source_text=clean_text,
        translated_text=translated_text,
        source_lang=src_lang,
        target_lang=tgt_lang,
        words=words,
        cached=False,
    )


@app.get("/words", response_model=List[SavedWord], dependencies=[Depends(verify_token)])
async def list_words(limit: int = 100):
    return await supabase_db.list_words(limit=limit)


@app.post("/words", response_model=SavedWord, dependencies=[Depends(verify_token)])
async def save_word(payload: SaveWordRequest):
    return await supabase_db.save_word(payload)


@app.patch("/words/{word_id}/review", response_model=SavedWord, dependencies=[Depends(verify_token)])
async def review_word(word_id: str, payload: ReviewWordRequest):
    updated = await supabase_db.review_word(word_id, payload.known)
    if not updated:
        raise HTTPException(status_code=404, detail="Palabra no encontrada")
    return updated


@app.delete("/words/{word_id}", dependencies=[Depends(verify_token)])
async def delete_word(word_id: str):
    await supabase_db.delete_word(word_id)
    return {"deleted": True}
