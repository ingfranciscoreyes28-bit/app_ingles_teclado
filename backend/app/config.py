from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    app_api_token: str = "dev-token"
    gemini_api_key: str = ""
    gemini_model: str = "gemini-flash-lite-latest"

    translation_provider: str = "gemini"  # "gemini" o "groq"
    groq_api_key: str = ""
    groq_model: str = "llama-3.1-8b-instant"

    supabase_url: str = ""
    supabase_service_key: str = ""


settings = Settings()
