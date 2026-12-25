import ssl
from collections.abc import AsyncGenerator
from pathlib import Path
from urllib.parse import parse_qsl, urlencode, urlsplit, urlunsplit
from sqlalchemy.ext.asyncio import (
    AsyncSession,
    async_sessionmaker,
    create_async_engine,
)
from sqlalchemy.orm import DeclarativeBase
from app.config import BACKEND_DIR, get_settings

settings = get_settings()


class Base(DeclarativeBase):
    pass


DEFAULT_SUPABASE_CA_PATH = BACKEND_DIR / "certs" / "prod-ca-2021.crt"


def _resolve_ca_file(ca_file: str | None = None, is_supabase: bool = False) -> str | None:
    if ca_file:
        path = Path(ca_file)
        if not path.is_absolute():
            path = BACKEND_DIR / path
        return str(path)
    if is_supabase and DEFAULT_SUPABASE_CA_PATH.is_file():
        return str(DEFAULT_SUPABASE_CA_PATH)
    return None


def _build_ssl_context(ca_file: str | None = None) -> ssl.SSLContext:
    """Create a strictly verifying TLS context using an explicit CA file or certifi."""
    if ca_file:
        return ssl.create_default_context(cafile=ca_file)
    try:
        import certifi

        return ssl.create_default_context(cafile=certifi.where())
    except ImportError:
        return ssl.create_default_context()


def build_async_engine_config(
    raw_url: str,
    ssl_ca_file: str | None = None,
) -> tuple[str, dict]:
    """Normalize DATABASE_URL for SQLAlchemy asyncpg and configure Supabase SSL/pooler flags."""
    url = raw_url.strip()

    if url.startswith("sqlite"):
        return url, {"echo": False, "future": True}

    if url.startswith("postgres://"):
        url = "postgresql+asyncpg://" + url[len("postgres://") :]
    elif url.startswith("postgresql://"):
        url = "postgresql+asyncpg://" + url[len("postgresql://") :]

    parts = urlsplit(url)
    query_pairs = parse_qsl(parts.query, keep_blank_values=True)
    filtered_pairs: list[tuple[str, str]] = []
    sslmode = ""
    ssl_param = ""
    pgbouncer_param = ""

    for k, v in query_pairs:
        lk = k.lower()
        if lk == "sslmode":
            sslmode = v.lower()
        elif lk == "ssl":
            ssl_param = v.lower()
        elif lk == "pgbouncer":
            pgbouncer_param = v.lower()
        else:
            filtered_pairs.append((k, v))

    normalized_url = urlunsplit(
        (parts.scheme, parts.netloc, parts.path, urlencode(filtered_pairs), parts.fragment)
    )

    host = (parts.hostname or "").lower()
    port = parts.port
    is_supabase = host.endswith(".supabase.co") or host.endswith(".supabase.com")
    is_pooler = "pooler.supabase" in host or port == 6543 or pgbouncer_param == "true"
    needs_ssl = (
        is_supabase
        or bool(ssl_ca_file)
        or sslmode in {"require", "verify-ca", "verify-full"}
        or ssl_param in {"true", "1", "require", "verify-ca", "verify-full"}
    )

    engine_kwargs: dict = {
        "echo": False,
        "future": True,
        "pool_pre_ping": True,
    }
    connect_args: dict = {}

    if needs_ssl:
        resolved_ca = _resolve_ca_file(ssl_ca_file, is_supabase=is_supabase)
        connect_args["ssl"] = _build_ssl_context(resolved_ca)

    if is_pooler:
        # Supavisor / PgBouncer transaction poolers do not support persistent prepared statements.
        connect_args["statement_cache_size"] = 0
        connect_args["prepared_statement_cache_size"] = 0

    if connect_args:
        engine_kwargs["connect_args"] = connect_args

    return normalized_url, engine_kwargs


database_url, engine_kwargs = build_async_engine_config(
    settings.database_url,
    ssl_ca_file=settings.db_ssl_ca_file,
)

engine = create_async_engine(database_url, **engine_kwargs)

AsyncSessionLocal = async_sessionmaker(
    bind=engine,
    class_=AsyncSession,
    expire_on_commit=False,
    autoflush=False,
)


async def get_db() -> AsyncGenerator[AsyncSession, None]:
    async with AsyncSessionLocal() as session:
        try:
            yield session
        finally:
            await session.close()


async def init_db_schema() -> None:
    """Create tables if they do not exist (used mainly by tests/bootstrap)."""
    import app.models.entities  # noqa: F401

    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
