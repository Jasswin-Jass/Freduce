from datetime import date, datetime, time, timedelta, timezone

IST = timezone(timedelta(hours=5, minutes=30), name="Asia/Kolkata")


def now_utc() -> datetime:
    return datetime.now(timezone.utc)


def now_ist() -> datetime:
    return datetime.now(IST)


def today_ist() -> date:
    return now_ist().date()


def today_ist_str() -> str:
    return today_ist().isoformat()


def default_deadline_utc(meal_date: date) -> datetime:
    """Previous day at 8:00 PM Asia/Kolkata converted to UTC."""
    prev_day = meal_date - timedelta(days=1)
    deadline_ist = datetime.combine(prev_day, time(hour=20, minute=0), tzinfo=IST)
    return deadline_ist.astimezone(timezone.utc)


def ensure_utc(dt: datetime | None) -> datetime | None:
    if dt is None:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def is_deadline_passed(deadline: datetime | None) -> bool:
    if deadline is None:
        return False
    return now_utc() > ensure_utc(deadline)  # type: ignore[operator]
