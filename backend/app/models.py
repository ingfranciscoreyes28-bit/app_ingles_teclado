from typing import List, Optional
from pydantic import BaseModel, Field


class WordPair(BaseModel):
    source: str = Field(..., description="Palabra o frase corta en el idioma origen")
    target: str = Field(..., description="Palabra o frase corta equivalente en el idioma destino")


class TranslateRequest(BaseModel):
    text: str = Field(..., min_length=1, max_length=600)
    source_lang: Optional[str] = None
    target_lang: Optional[str] = None


class TranslateResponse(BaseModel):
    source_text: str
    translated_text: str
    source_lang: str
    target_lang: str
    words: List[WordPair] = Field(default_factory=list)
    cached: bool = False


class SaveWordRequest(BaseModel):
    source_word: str = Field(..., min_length=1, max_length=120)
    target_word: str = Field(..., min_length=1, max_length=120)
    source_lang: str = "es"
    target_lang: str = "en"
    context_source: str = ""
    context_target: str = ""


class SavedWord(BaseModel):
    id: str
    source_word: str
    target_word: str
    source_lang: str
    target_lang: str
    context_source: str = ""
    context_target: str = ""
    mastery_level: int = 0
    times_reviewed: int = 0
    last_reviewed_at: Optional[str] = None
    created_at: Optional[str] = None


class ReviewWordRequest(BaseModel):
    known: bool = Field(..., description="true si deslizo a la derecha (me la se), false si deslizo a la izquierda")


class UserSettingsModel(BaseModel):
    source_lang: str = "es"
    target_lang: str = "en"
    auto_save_on_tap: bool = True
