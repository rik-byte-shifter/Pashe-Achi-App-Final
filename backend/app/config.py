from functools import lru_cache
from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Application settings loaded from environment variables or .env."""

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_env: str = Field(default="development")
    app_name: str = Field(default="Pashe Achi API")
    api_v1_prefix: str = Field(default="/api/v1")

    database_url: str = Field(
        default="postgresql+asyncpg://postgres:postgres@localhost:5432/pashe_achi"
    )
    db_pool_size: int = Field(default=10, ge=1, le=100)
    db_max_overflow: int = Field(default=20, ge=0, le=100)
    db_pool_timeout: int = Field(default=30, ge=1, le=120)
    db_pool_recycle: int = Field(default=1800, ge=60)
    db_echo: bool = Field(default=False)

    jwt_secret_key: str = Field(default="dev-only-jwt-secret-change-me-32bytes")
    jwt_issuer: str = Field(default="pashe-achi-api")
    jwt_audience: str = Field(default="pashe-achi-clients")
    access_token_expire_minutes: int = Field(default=15, ge=1, le=60)
    refresh_token_expire_days: int = Field(default=14, ge=1, le=90)
    email_verify_expire_hours: int = Field(default=24, ge=1, le=168)
    password_reset_expire_minutes: int = Field(default=30, ge=5, le=120)

    google_client_id: str = Field(default="")
    gemini_api_key: str = Field(default="")
    groq_api_key: str = Field(default="")
    openrouter_api_key: str = Field(default="")
    openweather_api_key: str = Field(default="")
    ors_key: str = Field(default="")
    ai_provider_order: str = Field(default="gemini,groq,openrouter")
    ai_daily_user_limit: int = Field(default=30, ge=1, le=1000)

    email_provider: str = Field(default="console")
    smtp_host: str = Field(default="")
    smtp_port: int = Field(default=587)
    smtp_username: str = Field(default="")
    smtp_password: str = Field(default="")
    email_from: str = Field(default="")
    public_url: str = Field(default="")
    discovery_topic: str = Field(default="pashe-achi-rik2204051-server")
    web_app_dir: str = Field(default="../build/web")
    admin_app_dir: str = Field(default="../admin_dashboard/dist")
    cookie_secure: bool = Field(default=True)

    field_encryption_key: str = Field(default="")


@lru_cache
def get_settings() -> Settings:
    return Settings()
