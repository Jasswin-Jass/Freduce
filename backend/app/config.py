from functools import lru_cache
from pathlib import Path
from pydantic_settings import BaseSettings, SettingsConfigDict

BACKEND_DIR = Path(__file__).resolve().parent.parent


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=BACKEND_DIR / ".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = "FReduce API"
    app_version: str = "2.0.0"
    environment: str = "development"
    debug: bool = True

    database_url: str = "postgresql+asyncpg://postgres:postgres@localhost:5432/freduce"
    db_ssl_ca_file: str | None = None

    jwt_secret_key: str = "dev-insecure-change-me-freduce-secret-key-minimum-32-bytes"
    jwt_algorithm: str = "HS256"
    access_token_expire_minutes: int = 60
    refresh_token_expire_days: int = 7

    hostel_name: str = "FReduce Hostel"
    default_total_students: int = 800
    default_safety_margin_pct: float = 0.05
    timezone: str = "Asia/Kolkata"

    cors_origins: str = "*"

    seed_admin_email: str = "admin@freduce.edu"
    seed_admin_password: str = "Admin@123"
    seed_student_password: str = "Student@123"

    ml_artifacts_dir: Path = BACKEND_DIR / "app" / "ml" / "artifacts"

    @property
    def cors_origin_list(self) -> list[str]:
        if self.cors_origins.strip() == "*":
            return ["*"]
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
