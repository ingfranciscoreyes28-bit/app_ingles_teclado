from datetime import datetime, timezone
from typing import Any, Dict, List, Optional
import httpx

from .config import settings
from .models import SavedWord, SaveWordRequest, UserSettingsModel, WordPair


class SupabaseClient:
    """Cliente REST ultra-liviano contra Supabase PostgREST (minimo uso de RAM)."""

    def __init__(self) -> None:
        self._client = httpx.AsyncClient(timeout=8.0)

    @property
    def enabled(self) -> bool:
        return bool(settings.supabase_url and settings.supabase_service_key)

    @property
    def _base_url(self) -> str:
        return f"{settings.supabase_url.rstrip('/')}/rest/v1"

    @property
    def _headers(self) -> Dict[str, str]:
        headers = {
            "apikey": settings.supabase_service_key,
            "Content-Type": "application/json",
        }
        # Las llaves nuevas de Supabase (sb_secret_...) se autentican solo con 'apikey'.
        # Las llaves JWT clasicas (eyJ...) tambien llevan Authorization: Bearer.
        if settings.supabase_service_key.startswith("eyJ"):
            headers["Authorization"] = f"Bearer {settings.supabase_service_key}"
        return headers

    async def close(self) -> None:
        await self._client.aclose()

    # -------------------- SETTINGS --------------------

    async def get_settings(self) -> UserSettingsModel:
        if not self.enabled:
            return UserSettingsModel()
        resp = await self._client.get(
            f"{self._base_url}/user_settings",
            headers=self._headers,
            params={"id": "eq.1", "select": "source_lang,target_lang,auto_save_on_tap"},
        )
        resp.raise_for_status()
        rows = resp.json()
        if not rows:
            return UserSettingsModel()
        return UserSettingsModel(**rows[0])

    async def update_settings(self, payload: UserSettingsModel) -> UserSettingsModel:
        if not self.enabled:
            return payload
        body = {
            "id": 1,
            "source_lang": payload.source_lang,
            "target_lang": payload.target_lang,
            "auto_save_on_tap": payload.auto_save_on_tap,
            "updated_at": datetime.now(timezone.utc).isoformat(),
        }
        headers = {**self._headers, "Prefer": "resolution=merge-duplicates,return=representation"}
        resp = await self._client.post(
            f"{self._base_url}/user_settings",
            headers=headers,
            json=body,
        )
        resp.raise_for_status()
        rows = resp.json()
        return UserSettingsModel(**rows[0]) if rows else payload

    # -------------------- CACHE --------------------

    async def get_cached_translation(self, cache_key: str) -> Optional[Dict[str, Any]]:
        if not self.enabled:
            return None
        try:
            resp = await self._client.get(
                f"{self._base_url}/translation_cache",
                headers=self._headers,
                params={
                    "cache_key": f"eq.{cache_key}",
                    "select": "translated_text,words,hit_count",
                    "limit": "1",
                },
            )
            resp.raise_for_status()
            rows = resp.json()
            if not rows:
                return None
            return rows[0]
        except Exception:
            return None

    async def save_cached_translation(
        self,
        cache_key: str,
        source_text: str,
        source_lang: str,
        target_lang: str,
        translated_text: str,
        words: List[WordPair],
    ) -> None:
        if not self.enabled:
            return
        try:
            body = {
                "cache_key": cache_key,
                "source_text": source_text,
                "source_lang": source_lang,
                "target_lang": target_lang,
                "translated_text": translated_text,
                "words": [w.model_dump() for w in words],
                "last_used_at": datetime.now(timezone.utc).isoformat(),
            }
            headers = {**self._headers, "Prefer": "resolution=merge-duplicates"}
            await self._client.post(
                f"{self._base_url}/translation_cache",
                headers=headers,
                params={"on_conflict": "cache_key"},
                json=body,
            )
        except Exception:
            pass

    # -------------------- SAVED WORDS --------------------

    async def list_words(self, limit: int = 100) -> List[SavedWord]:
        if not self.enabled:
            return []
        resp = await self._client.get(
            f"{self._base_url}/saved_words",
            headers=self._headers,
            params={
                "select": "*",
                "order": "created_at.desc",
                "limit": str(limit),
            },
        )
        resp.raise_for_status()
        return [SavedWord(**row) for row in resp.json()]

    async def save_word(self, payload: SaveWordRequest) -> SavedWord:
        if not self.enabled:
            return SavedWord(id="local-dev", **payload.model_dump())

        # Buscar si ya existe el par (case-insensitive)
        existing = await self._client.get(
            f"{self._base_url}/saved_words",
            headers=self._headers,
            params={
                "source_word": f"ilike.{payload.source_word.strip()}",
                "target_word": f"ilike.{payload.target_word.strip()}",
                "source_lang": f"eq.{payload.source_lang}",
                "target_lang": f"eq.{payload.target_lang}",
                "limit": "1",
            },
        )
        existing.raise_for_status()
        rows = existing.json()
        if rows:
            return SavedWord(**rows[0])

        headers = {**self._headers, "Prefer": "return=representation"}
        body = {
            "source_word": payload.source_word.strip(),
            "target_word": payload.target_word.strip(),
            "source_lang": payload.source_lang,
            "target_lang": payload.target_lang,
            "context_source": payload.context_source.strip(),
            "context_target": payload.context_target.strip(),
        }
        resp = await self._client.post(
            f"{self._base_url}/saved_words",
            headers=headers,
            json=body,
        )
        resp.raise_for_status()
        return SavedWord(**resp.json()[0])

    async def review_word(self, word_id: str, known: bool) -> Optional[SavedWord]:
        if not self.enabled:
            return None
        current_resp = await self._client.get(
            f"{self._base_url}/saved_words",
            headers=self._headers,
            params={"id": f"eq.{word_id}", "limit": "1"},
        )
        current_resp.raise_for_status()
        rows = current_resp.json()
        if not rows:
            return None

        current = rows[0]
        new_mastery = min(5, current["mastery_level"] + 1) if known else max(0, current["mastery_level"] - 1)
        body = {
            "mastery_level": new_mastery,
            "times_reviewed": current["times_reviewed"] + 1,
            "last_reviewed_at": datetime.now(timezone.utc).isoformat(),
        }
        headers = {**self._headers, "Prefer": "return=representation"}
        resp = await self._client.patch(
            f"{self._base_url}/saved_words",
            headers=headers,
            params={"id": f"eq.{word_id}"},
            json=body,
        )
        resp.raise_for_status()
        updated = resp.json()
        return SavedWord(**updated[0]) if updated else None

    async def delete_word(self, word_id: str) -> bool:
        if not self.enabled:
            return True
        resp = await self._client.delete(
            f"{self._base_url}/saved_words",
            headers=self._headers,
            params={"id": f"eq.{word_id}"},
        )
        resp.raise_for_status()
        return True


supabase_db = SupabaseClient()
