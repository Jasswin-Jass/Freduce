"""Idempotent migration script to upgrade an existing PostgreSQL (or SQLite) DB
to multi-hostel support.

Steps performed safely (re-running is a no-op):
1. Creates the `hostels` table if missing.
2. Ensures at least one default hostel (`BLK-A`) exists, copying values from legacy
   `hostel_settings` (id=1) when present.
3. Adds nullable `hostel_id` foreign-key columns and indexes to `users` and `meals`.
4. Backfills any `users.hostel_id IS NULL` and `meals.hostel_id IS NULL` to the
   default hostel's id.
5. Replaces legacy unique constraint `uq_meals_date_type` on `meals` with
   `uq_meals_hostel_date_type` (`hostel_id`, `meal_date`, `meal_type`).

Usage:
    python -m app.migrate_multi_hostel
"""

from __future__ import annotations

import asyncio
from sqlalchemy import inspect, text
from sqlalchemy.engine import Connection

from app.config import get_settings
from app.database import Base, engine
from app.models.entities import Hostel  # noqa: F401  (registers metadata)

settings = get_settings()


def _migrate_sync(conn: Connection) -> list[str]:
    actions: list[str] = []
    dialect = conn.dialect.name
    inspector = inspect(conn)

    # 1. Create `hostels` table if missing
    if not inspector.has_table("hostels"):
        Base.metadata.tables["hostels"].create(bind=conn, checkfirst=True)
        actions.append("Created table `hostels`.")
    else:
        actions.append("Table `hostels` already exists.")

    # Refresh inspector after possible DDL
    inspector = inspect(conn)

    # 2. Ensure default hostel row exists (inherit legacy `hostel_settings` values if present)
    default_hostel_id = conn.execute(
        text("SELECT id FROM hostels ORDER BY id ASC LIMIT 1")
    ).scalar_one_or_none()

    if default_hostel_id is None:
        hostel_name = settings.hostel_name
        total_students = settings.default_total_students
        safety_margin = settings.default_safety_margin_pct
        tz = settings.timezone

        if inspector.has_table("hostel_settings"):
            legacy = conn.execute(
                text(
                    "SELECT hostel_name, total_enrolled_students, "
                    "default_safety_margin_pct, timezone "
                    "FROM hostel_settings WHERE id = 1"
                )
            ).mappings().first()
            if legacy is not None:
                hostel_name = legacy["hostel_name"] or hostel_name
                total_students = legacy["total_enrolled_students"] or total_students
                if legacy["default_safety_margin_pct"] is not None:
                    safety_margin = legacy["default_safety_margin_pct"]
                tz = legacy["timezone"] or tz

        if hostel_name == "FReduce Hostel":
            hostel_name = "Block A - Men's Hostel"

        conn.execute(
            text(
                "INSERT INTO hostels "
                "(college_name, hostel_name, hostel_code, total_enrolled_students, "
                "default_safety_margin_pct, timezone, created_at, updated_at) "
                "VALUES (:college, :name, :code, :students, :margin, :tz, "
                "CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)"
            ),
            {
                "college": "FReduce Engineering College",
                "name": hostel_name,
                "code": "BLK-A",
                "students": int(total_students),
                "margin": float(safety_margin),
                "tz": tz,
            },
        )
        default_hostel_id = conn.execute(
            text("SELECT id FROM hostels WHERE hostel_code = 'BLK-A' LIMIT 1")
        ).scalar_one()
        actions.append(f"Created default hostel BLK-A (id={default_hostel_id}).")
    else:
        actions.append(f"Default hostel already present (id={default_hostel_id}).")

    # 3. Add `hostel_id` column + index to `users` and `meals`
    for table_name, on_delete in (("users", "SET NULL"), ("meals", "CASCADE")):
        if not inspector.has_table(table_name):
            actions.append(f"Skipped `{table_name}` (table does not exist yet).")
            continue

        cols = {c["name"] for c in inspector.get_columns(table_name)}
        if "hostel_id" not in cols:
            if dialect == "postgresql":
                conn.execute(
                    text(
                        f"ALTER TABLE {table_name} "
                        f"ADD COLUMN IF NOT EXISTS hostel_id INTEGER "
                        f"REFERENCES hostels(id) ON DELETE {on_delete}"
                    )
                )
            else:
                conn.execute(
                    text(
                        f"ALTER TABLE {table_name} "
                        f"ADD COLUMN hostel_id INTEGER REFERENCES hostels(id)"
                    )
                )
            actions.append(f"Added column `{table_name}.hostel_id`.")
        else:
            actions.append(f"Column `{table_name}.hostel_id` already exists.")

        conn.execute(
            text(
                f"CREATE INDEX IF NOT EXISTS ix_{table_name}_hostel_id "
                f"ON {table_name} (hostel_id)"
            )
        )

        # 4. Backfill NULL hostel_id rows
        updated = conn.execute(
            text(f"UPDATE {table_name} SET hostel_id = :hid WHERE hostel_id IS NULL"),
            {"hid": int(default_hostel_id)},
        )
        if updated.rowcount:
            actions.append(
                f"Backfilled {updated.rowcount} row(s) in `{table_name}` to hostel_id={default_hostel_id}."
            )

    # 5. Update `meals` unique constraint to (hostel_id, meal_date, meal_type)
    if inspector.has_table("meals"):
        inspector = inspect(conn)
        uqs = {uq["name"] for uq in inspector.get_unique_constraints("meals") if uq.get("name")}
        idxs = {ix["name"] for ix in inspector.get_indexes("meals") if ix.get("name")}

        if dialect == "postgresql":
            if "uq_meals_date_type" in uqs:
                conn.execute(
                    text("ALTER TABLE meals DROP CONSTRAINT IF EXISTS uq_meals_date_type")
                )
                actions.append("Dropped legacy constraint `uq_meals_date_type`.")
            if "uq_meals_hostel_date_type" not in uqs:
                conn.execute(
                    text(
                        "ALTER TABLE meals "
                        "ADD CONSTRAINT uq_meals_hostel_date_type "
                        "UNIQUE (hostel_id, meal_date, meal_type)"
                    )
                )
                actions.append("Added unique constraint `uq_meals_hostel_date_type`.")
            else:
                actions.append("Unique constraint `uq_meals_hostel_date_type` already exists.")
        else:
            # SQLite cannot drop table constraints directly; ensure composite unique index exists
            if "uq_meals_hostel_date_type" not in uqs and "uq_meals_hostel_date_type" not in idxs:
                conn.execute(
                    text(
                        "CREATE UNIQUE INDEX IF NOT EXISTS uq_meals_hostel_date_type "
                        "ON meals (hostel_id, meal_date, meal_type)"
                    )
                )
                actions.append("Created unique index `uq_meals_hostel_date_type`.")
            else:
                actions.append("Unique index/constraint `uq_meals_hostel_date_type` already exists.")

    return actions


async def migrate_multi_hostel() -> list[str]:
    async with engine.begin() as conn:
        return await conn.run_sync(_migrate_sync)


async def main() -> None:
    actions = await migrate_multi_hostel()
    for line in actions:
        print(f"- {line}")
    print("Multi-hostel migration completed successfully.")
    await engine.dispose()


if __name__ == "__main__":
    asyncio.run(main())
