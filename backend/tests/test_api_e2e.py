from datetime import timedelta
import os
import pytest
import pytest_asyncio
from httpx import ASGITransport, AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

# Use an isolated temporary SQLite async DB for automated CI testing without mutating local Postgres
os.environ["DATABASE_URL"] = "sqlite+aiosqlite:///:memory:"

from app.core.timezone import now_utc, today_ist
from app.database import Base, get_db
from app.main import app
from app.ml.predictor import predictor
from app.seed import seed_database


@pytest_asyncio.fixture(scope="module")
async def test_client():
    engine = create_async_engine("sqlite+aiosqlite:///:memory:", echo=False, future=True)
    session_maker = async_sessionmaker(bind=engine, class_=AsyncSession, expire_on_commit=False)

    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)

    # Load existing trained champion model (fast)
    predictor.load(auto_train_if_missing=True)

    async with session_maker() as seed_session:
        await seed_database(seed_session, run_ml_if_needed=True)

    async def override_get_db():
        async with session_maker() as session:
            yield session

    app.dependency_overrides[get_db] = override_get_db

    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        yield client

    app.dependency_overrides.clear()
    await engine.dispose()


async def _login(client: AsyncClient, email: str, password: str) -> dict:
    res = await client.post("/api/auth/login", json={"email": email, "password": password})
    assert res.status_code == 200, res.text
    return res.json()


@pytest.mark.asyncio
async def test_health_and_reference_endpoints(test_client: AsyncClient):
    res = await test_client.get("/health")
    assert res.status_code == 200
    body = res.json()
    assert body["status"] == "ok"
    assert body["ml_loaded"] is True

    courses = await test_client.get("/api/courses")
    assert courses.status_code == 200
    assert any(c["code"] == "BCM" for c in courses.json())

    years = await test_client.get("/api/study-years")
    assert years.status_code == 200
    assert len(years.json()) == 4


@pytest.mark.asyncio
async def test_auth_registration_refresh_and_rbac(test_client: AsyncClient):
    courses = (await test_client.get("/api/courses")).json()
    cse = next(c for c in courses if c["code"] == "CSE")
    years = (await test_client.get("/api/study-years")).json()

    # Dynamic roll-number check: CSE student should succeed even though CSE wasn't in old regex!
    bad = await test_client.post(
        "/api/auth/register",
        json={
            "email": "mismatch@freduce.edu",
            "password": "Password123",
            "full_name": "Bad Roll",
            "roll_number": "25BCM999",
            "course_id": cse["id"],
            "study_year_id": years[0]["id"],
        },
    )
    assert bad.status_code == 400

    reg = await test_client.post(
        "/api/auth/register",
        json={
            "email": "newcse@freduce.edu",
            "password": "Password123",
            "full_name": "Tamil Selvan",
            "roll_number": "25CSE777",
            "course_id": cse["id"],
            "study_year_id": years[0]["id"],
        },
    )
    assert reg.status_code == 201, reg.text
    tokens = reg.json()
    assert tokens["user"]["barcode_value"] == "25CSE777"
    assert tokens["user"]["role"] == "student"

    # Refresh token rotation
    ref = await test_client.post("/api/auth/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert ref.status_code == 200
    assert ref.json()["refresh_token"] != tokens["refresh_token"]

    # RBAC: student cannot access admin ML metrics or barcode scan
    st_headers = {"Authorization": f"Bearer {ref.json()['access_token']}"}
    assert (await test_client.get("/api/ml/metrics", headers=st_headers)).status_code == 403


@pytest.mark.asyncio
async def test_meal_lifecycle_responses_barcode_waste_and_ml(test_client: AsyncClient):
    admin_auth = await _login(test_client, "admin@freduce.edu", "Admin@123")
    admin_h = {"Authorization": f"Bearer {admin_auth['access_token']}"}

    student_auth = await _login(test_client, "25bcm539@freduce.edu", "Student@123")
    student_h = {"Authorization": f"Bearer {student_auth['access_token']}"}

    # Upcoming filter actually respects `days`
    up7 = await test_client.get("/api/meals/upcoming?days=3", headers=student_h)
    assert up7.status_code == 200
    dates = {m["meal_date"] for m in up7.json()}
    assert len(dates) <= 3

    # Create a future meal atomically
    food_items = (await test_client.get("/api/food-items", headers=admin_h)).json()
    rice = next(f for f in food_items if f["name"] == "Rice")
    sambar = next(f for f in food_items if f["name"] == "Sambar")
    future_date = (today_ist() + timedelta(days=20)).isoformat()
    deadline = (now_utc() + timedelta(days=10)).isoformat()

    created_res = await test_client.post(
        "/api/meals",
        headers=admin_h,
        json={
            "meal_date": future_date,
            "meal_type": "lunch",
            "menu_name": "Rice + Sambar Special",
            "response_deadline": deadline,
            "is_special_menu": True,
            "items": [
                {"food_item_id": rice["id"], "portion_grams": 240},
                {"food_item_id": sambar["id"], "portion_grams": 150},
            ],
        },
    )
    assert created_res.status_code == 201, created_res.text
    meal = created_res.json()
    meal_id = meal["id"]

    # Duplicate meal check
    dup = await test_client.get(
        f"/api/meals/check-duplicate?meal_date={future_date}&meal_type=lunch", headers=admin_h
    )
    assert dup.json()["exists"] is True

    # Update meal while open (regression test for MissingGreenlet on nested food_item)
    curd = next(f for f in food_items if f["name"] == "Curd")
    upd_res = await test_client.put(
        f"/api/meals/{meal_id}",
        headers=admin_h,
        json={
            "menu_name": "Rice + Sambar + Curd Special",
            "response_deadline": deadline,
            "current_items": [
                {"id": meal["meal_items"][0]["id"], "food_item_id": rice["id"], "portion_grams": 250},
                {"id": meal["meal_items"][1]["id"], "food_item_id": sambar["id"], "portion_grams": 150},
                {"food_item_id": curd["id"], "portion_grams": 100},
            ],
        },
    )
    assert upd_res.status_code == 200, upd_res.text
    assert len(upd_res.json()["meal_items"]) == 3
    assert any(mi["food_items"]["name"] == "Curd" for mi in upd_res.json()["meal_items"])

    # Student submits preference
    mi_rice = meal["meal_items"][0]["id"]
    mi_sambar = meal["meal_items"][1]["id"]
    save_r = await test_client.put(
        "/api/responses",
        headers=student_h,
        json={"meal_id": meal_id, "responses": {mi_rice: True, mi_sambar: False}},
    )
    assert save_r.status_code == 200, save_r.text

    # Demand aggregations & course/year filter
    dem = await test_client.get(f"/api/dashboard/meals/{meal_id}/demand", headers=admin_h)
    assert dem.status_code == 200
    assert any(d["food_name"] == "Rice" and d["wants_count"] == 1 for d in dem.json())

    dem_cy = await test_client.get(
        f"/api/dashboard/meals/{meal_id}/demand-by-course-year", headers=admin_h
    )
    assert dem_cy.status_code == 200
    assert any(d["course_code"] == "BCM" and d["wants_count"] == 1 for d in dem_cy.json())

    # ML prediction (two-stage + snapshot persistence)
    fc = await test_client.get(f"/api/predictions/meals/{meal_id}?safety_blend=0.4", headers=admin_h)
    assert fc.status_code == 200, fc.text
    fc_body = fc.json()
    assert fc_body["prediction_mode"] == "ml"
    assert fc_body["expected_attendance"] > 0
    assert len(fc_body["dishes"]) == 3

    # Barcode verification: declared YES student
    scan1 = await test_client.post(
        "/api/attendance/scan",
        headers=admin_h,
        json={"meal_id": meal_id, "barcode_value": "25bcm539", "scan_source": "hid_scanner"},
    )
    assert scan1.status_code == 200, scan1.text
    assert scan1.json()["scan_status"] == "declared_yes_attended"
    assert scan1.json()["already_scanned"] is False

    # Duplicate scan guard
    scan_dup = await test_client.post(
        "/api/attendance/scan",
        headers=admin_h,
        json={"meal_id": meal_id, "barcode_value": "25BCM539", "scan_source": "camera"},
    )
    assert scan_dup.status_code == 200
    assert scan_dup.json()["already_scanned"] is True
    assert scan_dup.json()["live_attendance_count"] == 1

    # Walk-in student (did not respond)
    scan_walkin = await test_client.post(
        "/api/attendance/scan",
        headers=admin_h,
        json={"meal_id": meal_id, "barcode_value": "25BDS214", "scan_source": "manual"},
    )
    assert scan_walkin.status_code == 200
    assert scan_walkin.json()["scan_status"] == "unannounced_walkin"

    # Unknown barcode returns 404
    scan_404 = await test_client.post(
        "/api/attendance/scan",
        headers=admin_h,
        json={"meal_id": meal_id, "barcode_value": "99ZZZ999", "scan_source": "hid_scanner"},
    )
    assert scan_404.status_code == 404

    # Attendance summary
    att_sum = await test_client.get(f"/api/attendance/meals/{meal_id}", headers=admin_h)
    assert att_sum.status_code == 200
    assert att_sum.json()["total_scanned"] == 2
    assert att_sum.json()["declared_yes_attended"] == 1
    assert att_sum.json()["unannounced_walkin"] == 1

    # Dish-level waste log creation
    wl_bad = await test_client.post(
        "/api/waste",
        headers=admin_h,
        json={
            "meal_id": meal_id,
            "prepared_portions": 100,
            "served_portions": 90,
            "wasted_portions": 20,
        },
    )
    assert wl_bad.status_code == 400

    wl_ok = await test_client.post(
        "/api/waste",
        headers=admin_h,
        json={
            "meal_id": meal_id,
            "prepared_portions": 100,
            "served_portions": 90,
            "wasted_portions": 10,
            "notes": "Post-service log",
            "items": [
                {"meal_item_id": mi_rice, "prepared_portions": 55, "served_portions": 50, "wasted_portions": 5},
                {"meal_item_id": mi_sambar, "prepared_portions": 45, "served_portions": 40, "wasted_portions": 5},
            ],
        },
    )
    assert wl_ok.status_code == 201, wl_ok.text
    assert wl_ok.json()["actual_attendance_count"] == 2  # auto-synced from barcode scans!
    assert len(wl_ok.json()["items"]) == 2
    assert wl_ok.json()["wasted_kg"] > 0

    # Menu is now locked for editing because waste log exists
    lock_edit = await test_client.put(
        f"/api/meals/{meal_id}",
        headers=admin_h,
        json={
            "menu_name": "Attempt Change",
            "response_deadline": deadline,
            "current_items": [{"id": mi_rice, "food_item_id": rice["id"], "portion_grams": 240}],
        },
    )
    assert lock_edit.status_code == 409

    # Student meal history reflects kept promise!
    hist = await test_client.get("/api/auth/me/history", headers=student_h)
    assert hist.status_code == 200
    h_entry = next(e for e in hist.json()["entries"] if e["meal_id"] == meal_id)
    assert h_entry["attended_verified"] is True
    assert h_entry["outcome"] == "kept_promise"

    # Waste statistics (7-day rollup)
    wstats = await test_client.get("/api/waste/statistics?days=7", headers=admin_h)
    assert wstats.status_code == 200
    assert len(wstats.json()) >= 1

    # Calendar & hostel settings endpoints
    cal = await test_client.get("/api/calendar", headers=admin_h)
    assert cal.status_code == 200
    assert any("Pongal" in ev["name"] for ev in cal.json())

    hset = await test_client.get("/api/settings/hostel", headers=admin_h)
    assert hset.status_code == 200
    assert hset.json()["total_enrolled_students"] == 800

    # Sustainability impact & ML metrics & what-if simulation
    impact = await test_client.get("/api/waste/sustainability-impact?days=30", headers=admin_h)
    assert impact.status_code == 200
    assert impact.json()["total_meals_logged"] >= 1
    assert impact.json()["estimated_water_wasted_liters"] > 0
    assert len(impact.json()["dish_breakdown"]) > 0

    metrics = await test_client.get("/api/ml/metrics", headers=admin_h)
    assert metrics.status_code == 200
    assert metrics.json()["attendance_mae_improvement_pct"] > 50

    sim = await test_client.post(
        "/api/predictions/simulate",
        headers=admin_h,
        json={
            "meal_date": future_date,
            "meal_type": "lunch",
            "total_enrolled_students": 800,
            "declared_yes_students": 640,
            "declared_response_count": 720,
            "is_pre_holiday": True,
            "safety_blend": 0.35,
        },
    )
    assert sim.status_code == 200
    assert len(sim.json()["dishes"]) >= 3
