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

    # Public student self-registration MUST be blocked (HTTP 403)
    blocked = await test_client.post(
        "/api/auth/register",
        json={
            "email": "outsider@freduce.edu",
            "password": "Password123",
            "full_name": "Outside Student",
            "roll_number": "25CSE888",
            "course_id": cse["id"],
            "study_year_id": years[0]["id"],
        },
    )
    assert blocked.status_code == 403
    assert "disabled" in blocked.json()["detail"].lower()

    # Only hostel admin can create a student account (scoped to admin's hostel)
    admin_auth = await _login(test_client, "admin@freduce.edu", "Admin@123")
    admin_h = {"Authorization": f"Bearer {admin_auth['access_token']}"}

    # Dynamic roll-number check: mismatched course code rejected
    bad = await test_client.post(
        "/api/admin/students",
        headers=admin_h,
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

    # Valid admin student creation succeeds
    reg = await test_client.post(
        "/api/admin/students",
        headers=admin_h,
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
    created_student = reg.json()
    assert created_student["barcode_value"] == "25CSE777"
    assert created_student["course_code"] == "CSE"

    # Created student can log in and refresh tokens
    tokens = await _login(test_client, "newcse@freduce.edu", "Password123")
    assert tokens["user"]["barcode_value"] == "25CSE777"
    assert tokens["user"]["role"] == "student"

    # Refresh token rotation
    ref = await test_client.post("/api/auth/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert ref.status_code == 200
    assert ref.json()["refresh_token"] != tokens["refresh_token"]

    # RBAC: student cannot access admin ML metrics, student management, template, or Excel import
    st_headers = {"Authorization": f"Bearer {ref.json()['access_token']}"}
    assert (await test_client.get("/api/ml/metrics", headers=st_headers)).status_code == 403
    assert (await test_client.get("/api/admin/students", headers=st_headers)).status_code == 403
    assert (await test_client.get("/api/admin/students/template", headers=st_headers)).status_code == 403
    assert (
        await test_client.post(
            "/api/admin/students/import",
            headers=st_headers,
            files={"file": ("students.xlsx", b"fake", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")},
        )
    ).status_code == 403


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


@pytest.mark.asyncio
async def test_multi_hostel_registration_dual_role_login_and_isolation(test_client: AsyncClient):
    # 1. Public GET /api/hostels returns seeded Block A and Block B
    hostels_res = await test_client.get("/api/hostels")
    assert hostels_res.status_code == 200, hostels_res.text
    hostels = hostels_res.json()
    assert len(hostels) >= 2
    expected_keys = {
        "id",
        "college_name",
        "hostel_name",
        "hostel_code",
        "total_enrolled_students",
        "default_safety_margin_pct",
        "timezone",
    }
    assert expected_keys.issubset(hostels[0].keys())
    codes = {h["hostel_code"] for h in hostels}
    assert {"BLK-A", "BLK-B"}.issubset(codes)
    hostel_a = next(h for h in hostels if h["hostel_code"] == "BLK-A")
    hostel_b = next(h for h in hostels if h["hostel_code"] == "BLK-B")

    # 2. Dual-role login expected_role mismatch -> HTTP 403 with clear message
    mismatch_admin = await test_client.post(
        "/api/auth/login",
        json={
            "email": "admin@freduce.edu",
            "password": "Admin@123",
            "expected_role": "student",
        },
    )
    assert mismatch_admin.status_code == 403
    assert "Hostel / Admin" in mismatch_admin.json()["detail"]

    mismatch_student = await test_client.post(
        "/api/auth/login",
        json={
            "email": "25bcm539@freduce.edu",
            "password": "Student@123",
            "expected_role": "staff_admin",
        },
    )
    assert mismatch_student.status_code == 403
    assert "Student" in mismatch_student.json()["detail"]

    # Matching expected_role succeeds
    admin_a_login = await test_client.post(
        "/api/auth/login",
        json={
            "email": "admin@freduce.edu",
            "password": "Admin@123",
            "expected_role": "staff_admin",
        },
    )
    assert admin_a_login.status_code == 200
    assert admin_a_login.json()["user"]["hostel_code"] == "BLK-A"
    admin_a_h = {"Authorization": f"Bearer {admin_a_login.json()['access_token']}"}

    admin_b_login = await test_client.post(
        "/api/auth/login",
        json={
            "email": "admin.b@freduce.edu",
            "password": "Admin@123",
            "expected_role": "staff_admin",
        },
    )
    assert admin_b_login.status_code == 200
    assert admin_b_login.json()["user"]["hostel_code"] == "BLK-B"
    admin_b_h = {"Authorization": f"Bearer {admin_b_login.json()['access_token']}"}

    # 3. Public POST /api/auth/register-hostel atomically creates new hostel + staff_admin
    bad_code_res = await test_client.post(
        "/api/auth/register-hostel",
        json={
            "college_name": "FReduce Engineering College",
            "hostel_name": "Bad Code Hostel",
            "hostel_code": "INVALID CODE!",
            "total_enrolled_students": 300,
            "default_safety_margin_pct": 0.06,
            "full_name": "Warden X",
            "email": "badcode@freduce.edu",
            "password": "Password123",
        },
    )
    assert bad_code_res.status_code == 400

    reg_hostel_res = await test_client.post(
        "/api/auth/register-hostel",
        json={
            "college_name": "PSG College of Technology",
            "hostel_name": "Block C - PG Hostel",
            "hostel_code": "blk-c",
            "total_enrolled_students": 320,
            "default_safety_margin_pct": 0.07,
            "full_name": "Warden C",
            "email": "admin.c@freduce.edu",
            "password": "Password123",
        },
    )
    assert reg_hostel_res.status_code == 201, reg_hostel_res.text
    hc_body = reg_hostel_res.json()
    hc_user = hc_body["user"]
    assert hc_user["role"] == "staff_admin"
    assert hc_user["hostel_code"] == "BLK-C"
    assert hc_user["hostel_name"] == "Block C - PG Hostel"
    assert hc_user["college_name"] == "PSG College of Technology"
    assert hc_user["hostel_id"] is not None
    hostel_c_id = hc_user["hostel_id"]
    admin_c_h = {"Authorization": f"Bearer {hc_body['access_token']}"}

    # Duplicate hostel_code rejected with 409
    dup_code_res = await test_client.post(
        "/api/auth/register-hostel",
        json={
            "college_name": "PSG College of Technology",
            "hostel_name": "Duplicate Block C",
            "hostel_code": "BLK-C",
            "total_enrolled_students": 200,
            "default_safety_margin_pct": 0.05,
            "full_name": "Warden Dup",
            "email": "dup.c@freduce.edu",
            "password": "Password123",
        },
    )
    assert dup_code_res.status_code == 409

    # 4. Hostel C admin creates student in Hostel C (public /auth/register is disabled!)
    courses = (await test_client.get("/api/courses")).json()
    ece = next(c for c in courses if c["code"] == "ECE")
    years = (await test_client.get("/api/study-years")).json()

    blocked_self_reg = await test_client.post(
        "/api/auth/register",
        json={
            "email": "invalidhostel@freduce.edu",
            "password": "Password123",
            "full_name": "Invalid Hostel Student",
            "roll_number": "25ECE901",
            "course_id": ece["id"],
            "study_year_id": years[0]["id"],
            "hostel_id": 999999,
        },
    )
    assert blocked_self_reg.status_code == 403

    st_c_create = await test_client.post(
        "/api/admin/students",
        headers=admin_c_h,
        json={
            "email": "student.c@freduce.edu",
            "password": "Password123",
            "full_name": "Block C Student",
            "roll_number": "25ECE902",
            "course_id": ece["id"],
            "study_year_id": years[0]["id"],
        },
    )
    assert st_c_create.status_code == 201, st_c_create.text
    st_c_body = await _login(test_client, "student.c@freduce.edu", "Password123")
    assert st_c_body["user"]["hostel_id"] == hostel_c_id
    assert st_c_body["user"]["hostel_code"] == "BLK-C"
    assert st_c_body["user"]["college_name"] == "PSG College of Technology"
    st_c_h = {"Authorization": f"Bearer {st_c_body['access_token']}"}

    # Verify /api/settings/hostel isolation
    set_a = (await test_client.get("/api/settings/hostel", headers=admin_a_h)).json()
    set_b = (await test_client.get("/api/settings/hostel", headers=admin_b_h)).json()
    set_c = (await test_client.get("/api/settings/hostel", headers=admin_c_h)).json()
    assert set_a["id"] == hostel_a["id"] and set_a["total_enrolled_students"] == 800
    assert set_b["id"] == hostel_b["id"] and set_b["total_enrolled_students"] == 450
    assert set_c["id"] == hostel_c_id and set_c["total_enrolled_students"] == 320

    upd_c = await test_client.put(
        "/api/settings/hostel",
        headers=admin_c_h,
        json={"total_enrolled_students": 350, "default_safety_margin_pct": 0.08},
    )
    assert upd_c.status_code == 200
    assert upd_c.json()["total_enrolled_students"] == 350
    assert (await test_client.get("/api/settings/hostel", headers=admin_a_h)).json()["total_enrolled_students"] == 800

    # 5. Meals unique per (hostel_id, meal_date, meal_type) & complete isolation
    food_items = (await test_client.get("/api/food-items", headers=admin_a_h)).json()
    idli = next(f for f in food_items if f["name"] == "Idli")
    sambar = next(f for f in food_items if f["name"] == "Sambar")
    iso_date = (today_ist() + timedelta(days=25)).isoformat()
    iso_deadline = (now_utc() + timedelta(days=10)).isoformat()

    meal_a_res = await test_client.post(
        "/api/meals",
        headers=admin_a_h,
        json={
            "meal_date": iso_date,
            "meal_type": "breakfast",
            "menu_name": "Block A Idli Breakfast",
            "response_deadline": iso_deadline,
            "items": [{"food_item_id": idli["id"], "portion_grams": 180}],
        },
    )
    assert meal_a_res.status_code == 201, meal_a_res.text
    meal_a = meal_a_res.json()

    # Same date + meal_type in Hostel C MUST succeed (no cross-hostel conflict!)
    meal_c_res = await test_client.post(
        "/api/meals",
        headers=admin_c_h,
        json={
            "meal_date": iso_date,
            "meal_type": "breakfast",
            "menu_name": "Block C Idli + Sambar",
            "response_deadline": iso_deadline,
            "items": [
                {"food_item_id": idli["id"], "portion_grams": 180},
                {"food_item_id": sambar["id"], "portion_grams": 150},
            ],
        },
    )
    assert meal_c_res.status_code == 201, meal_c_res.text
    meal_c = meal_c_res.json()
    assert meal_a["id"] != meal_c["id"]

    # Hostel A cannot see Hostel C's meal via detail, edit-data, demand, attendance, predictions, waste
    assert (await test_client.get(f"/api/meals/{meal_c['id']}", headers=admin_a_h)).status_code == 404
    assert (await test_client.get(f"/api/meals/{meal_c['id']}/edit-data", headers=admin_a_h)).status_code == 404
    assert (await test_client.get(f"/api/dashboard/meals/{meal_c['id']}/demand", headers=admin_a_h)).status_code == 404
    assert (await test_client.get(f"/api/dashboard/meals/{meal_c['id']}/demand-by-course-year", headers=admin_a_h)).status_code == 404
    assert (await test_client.get(f"/api/attendance/meals/{meal_c['id']}", headers=admin_a_h)).status_code == 404
    assert (await test_client.get(f"/api/predictions/meals/{meal_c['id']}", headers=admin_a_h)).status_code == 404
    assert (await test_client.get(f"/api/waste/meals/{meal_c['id']}", headers=admin_a_h)).status_code == 404

    # Block C student has zero meals from Block A or B in /today and /me/history
    c_today = await test_client.get(f"/api/meals/today?meal_date={iso_date}", headers=st_c_h)
    assert c_today.status_code == 200
    assert [m["id"] for m in c_today.json()] == [meal_c["id"]]

    c_hist = await test_client.get("/api/auth/me/history", headers=st_c_h)
    assert c_hist.status_code == 200
    assert [e["meal_id"] for e in c_hist.json()["entries"]] == [meal_c["id"]]

    # Same-hostel check on student response submission (Block C student -> Block A meal = 403)
    cross_resp = await test_client.put(
        "/api/responses",
        headers=st_c_h,
        json={
            "meal_id": meal_a["id"],
            "responses": {meal_a["meal_items"][0]["id"]: True},
        },
    )
    assert cross_resp.status_code == 403

    # Same-hostel check on barcode scan (Block A admin scanning Block C student = 403)
    cross_scan = await test_client.post(
        "/api/attendance/scan",
        headers=admin_a_h,
        json={"meal_id": meal_a["id"], "barcode_value": "25ECE902", "scan_source": "hid_scanner"},
    )
    assert cross_scan.status_code == 403

    # Block C admin scanning Block C student on Block C meal succeeds!
    valid_scan_c = await test_client.post(
        "/api/attendance/scan",
        headers=admin_c_h,
        json={"meal_id": meal_c["id"], "barcode_value": "25ECE902", "scan_source": "hid_scanner"},
    )
    assert valid_scan_c.status_code == 200

    # Block C has ZERO waste logs initially (isolated from Block A & B seeded waste history)
    stats_c = await test_client.get("/api/waste/statistics?days=30", headers=admin_c_h)
    assert stats_c.status_code == 200
    assert stats_c.json() == []

    impact_c = await test_client.get("/api/waste/sustainability-impact?days=30", headers=admin_c_h)
    assert impact_c.status_code == 200
    assert impact_c.json()["total_meals_logged"] == 0

    logs_c = await test_client.get("/api/waste/logs", headers=admin_c_h)
    assert logs_c.status_code == 200
    assert logs_c.json() == []

    # Block A & B waste stats are populated and distinct
    impact_a = (await test_client.get("/api/waste/sustainability-impact?days=30", headers=admin_a_h)).json()
    impact_b = (await test_client.get("/api/waste/sustainability-impact?days=30", headers=admin_b_h)).json()
    assert impact_a["total_meals_logged"] >= 20
    assert impact_b["total_meals_logged"] >= 20
    assert impact_a["total_prepared_kg"] > impact_b["total_prepared_kg"]


@pytest.mark.asyncio
async def test_admin_student_bulk_excel_import_and_isolation(test_client: AsyncClient):
    import io
    from openpyxl import Workbook, load_workbook

    admin_a = await _login(test_client, "admin@freduce.edu", "Admin@123")
    admin_a_h = {"Authorization": f"Bearer {admin_a['access_token']}"}
    admin_b = await _login(test_client, "admin.b@freduce.edu", "Admin@123")
    admin_b_h = {"Authorization": f"Bearer {admin_b['access_token']}"}

    # 1. Template download returns valid .xlsx workbook
    tpl_res = await test_client.get("/api/admin/students/template", headers=admin_a_h)
    assert tpl_res.status_code == 200
    assert "spreadsheetml.sheet" in tpl_res.headers["content-type"]
    tpl_wb = load_workbook(io.BytesIO(tpl_res.content))
    assert "Students" in tpl_wb.sheetnames
    assert "Instructions" in tpl_wb.sheetnames
    tpl_wb.close()

    # 2. Reject non-.xlsx uploads
    bad_ext = await test_client.post(
        "/api/admin/students/import",
        headers=admin_a_h,
        files={"file": ("students.csv", b"name,email\nA,a@b.com", "text/csv")},
    )
    assert bad_ext.status_code == 400

    # 3. Upload workbook with header aliases, valid rows, blank row, and invalid rows
    wb = Workbook()
    ws = wb.active
    ws.append(["Name", "Mail", "Pass", "Roll No", "Dept", "Year", "Barcode"])
    ws.append(["Kavitha Murugan", "25cse951@freduce.edu", "Pass@123", "25CSE951", "CSE", 1, ""])
    ws.append(["Surya Prakash", "24ece952@freduce.edu", 123456.0, "24ECE952", "ece", "2nd Year", "BAR952"])
    ws.append([None, None, None, None, None, None, None])  # Blank row skipped
    ws.append(["Bad Email", "not-an-email", "Pass@123", "25CSE953", "CSE", 1, ""])
    ws.append(["Short Pass", "25cse954@freduce.edu", "123", "25CSE954", "CSE", 1, ""])
    ws.append(["Dup In File", "25cse951@freduce.edu", "Pass@123", "25CSE955", "CSE", 1, ""])
    ws.append(["Existing DB", "25bcm539@freduce.edu", "Pass@123", "25BCM539", "BCM", 1, ""])
    ws.append(["Bad Roll", "25cse956@freduce.edu", "Pass@123", "25BCM956", "CSE", 1, ""])

    buf = io.BytesIO()
    wb.save(buf)
    wb.close()
    buf.seek(0)

    imp_res = await test_client.post(
        "/api/admin/students/import",
        headers=admin_a_h,
        files={
            "file": (
                "hostel_students.xlsx",
                buf.getvalue(),
                "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            )
        },
    )
    assert imp_res.status_code == 200, imp_res.text
    body = imp_res.json()
    assert body["total_rows"] == 7
    assert body["created_count"] == 2
    assert body["failed_count"] == 5
    error_rows = {e["row_number"] for e in body["errors"]}
    assert error_rows == {5, 6, 7, 8, 9}

    # Newly imported students can log in with exact Excel password & barcode defaults
    s1 = await _login(test_client, "25cse951@freduce.edu", "Pass@123")
    assert s1["user"]["barcode_value"] == "25CSE951"
    assert s1["user"]["hostel_code"] == "BLK-A"

    s2 = await _login(test_client, "24ece952@freduce.edu", "123456")
    assert s2["user"]["barcode_value"] == "BAR952"
    assert s2["user"]["study_years"]["year_number"] == 2

    # Hostel isolation: Block A list contains 25CSE951, Block B list does not
    list_a = (await test_client.get("/api/admin/students?search=25CSE951", headers=admin_a_h)).json()
    list_b = (await test_client.get("/api/admin/students?search=25CSE951", headers=admin_b_h)).json()
    assert len(list_a) == 1
    assert list_b == []
