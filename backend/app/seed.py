"""Idempotent database seed script tailored for a Tamil Nadu college hostel.

Usage (after setting DATABASE_URL in backend/.env and running schema creation/alembic):
    python -m app.seed
"""

from __future__ import annotations

import asyncio
import random
from datetime import timedelta
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import get_settings
from app.core.security import hash_password
from app.core.timezone import default_deadline_utc, today_ist
from app.database import AsyncSessionLocal, init_db_schema
from app.ml.data_generator import (
    TN_DISHES,
    build_tn_academic_calendar,
)
from app.ml.predictor import predictor
from app.ml.train import train_and_benchmark
from app.models.entities import (
    AcademicCalendarEvent,
    Course,
    FoodItem,
    FoodResponse,
    Hostel,
    HostelSetting,
    MLModelRun,
    Meal,
    MealAttendanceScan,
    MealItem,
    StudyYear,
    User,
    WasteLog,
    WasteLogItem,
)
from app.services.forecasting_service import compute_meal_forecast

settings = get_settings()

TN_COURSES = [
    ("BCM", "B.Com (Commerce)"),
    ("BDS", "B.Sc Data Science"),
    ("BCT", "B.Sc Computer Technology"),
    ("BIT", "B.Sc Information Technology"),
    ("CSE", "B.E Computer Science & Engineering"),
    ("ECE", "B.E Electronics & Communication"),
]

STUDY_YEARS = [
    (1, "1st Year"),
    (2, "2nd Year"),
    (3, "3rd Year"),
    (4, "4th Year"),
]

TN_STUDENT_NAMES = [
    "Karthik Subramanian", "Priya Darshini", "Aravind Krishnan", "Divya Bharathi",
    "Surya Prakash", "Ananya Raman", "Vigneshwaran S", "Keerthana Devi",
    "Pradeep Kumar", "Janani Murugan", "Harishankar R", "Nandhini Vel",
    "Dinesh Babu", "Aishwarya Lakshmi", "Santhosh Natarajan", "Soundarya M",
    "Kavin Raj", "Deepika Selvam", "Madhan Gopal", "Swathi Sundaram",
    "Ragul Pandian", "Pavithra K", "Saravanan T", "Mounika P",
    "Gokul Nath", "Abirami S", "Yuvaraj V", "Meenakshi R",
    "Ashwin Kumar", "Bhuvaneswari N",
]


async def seed_database(db: AsyncSession, *, run_ml_if_needed: bool = True) -> None:
    rng = random.Random(2026)

    # 1. Hostels (multi-hostel support) + legacy HostelSetting row
    hostel_specs = [
        (
            "FReduce Engineering College",
            "Block A - Men's Hostel",
            "BLK-A",
            settings.default_total_students,
            settings.default_safety_margin_pct,
        ),
        (
            "FReduce Engineering College",
            "Block B - Women's Hostel",
            "BLK-B",
            450,
            settings.default_safety_margin_pct,
        ),
    ]
    hostel_map: dict[str, Hostel] = {}
    for college, hname, hcode, enrolled, margin in hostel_specs:
        res = await db.execute(select(Hostel).where(Hostel.hostel_code == hcode))
        h = res.scalar_one_or_none()
        if h is None:
            h = Hostel(
                college_name=college,
                hostel_name=hname,
                hostel_code=hcode,
                total_enrolled_students=enrolled,
                default_safety_margin_pct=margin,
                timezone=settings.timezone,
            )
            db.add(h)
            await db.flush()
        hostel_map[hcode] = h

    hostel_a = hostel_map["BLK-A"]
    hostel_b = hostel_map["BLK-B"]

    setting = await db.get(HostelSetting, 1)
    if setting is None:
        db.add(
            HostelSetting(
                id=1,
                hostel_name=hostel_a.hostel_name,
                total_enrolled_students=hostel_a.total_enrolled_students,
                default_safety_margin_pct=hostel_a.default_safety_margin_pct,
                timezone=hostel_a.timezone,
            )
        )

    # 2. Courses
    course_map: dict[str, Course] = {}
    for code, name in TN_COURSES:
        res = await db.execute(select(Course).where(Course.code == code))
        c = res.scalar_one_or_none()
        if c is None:
            c = Course(code=code, name=name, active=True)
            db.add(c)
            await db.flush()
        course_map[code] = c

    # 3. Study years
    year_map: dict[int, StudyYear] = {}
    for num, label in STUDY_YEARS:
        res = await db.execute(select(StudyYear).where(StudyYear.year_number == num))
        sy = res.scalar_one_or_none()
        if sy is None:
            sy = StudyYear(year_number=num, label=label)
            db.add(sy)
            await db.flush()
        year_map[num] = sy

    # 4. Food catalogue (30 authentic TN dishes with sustainability costs)
    food_map: dict[str, FoodItem] = {}
    for dp in TN_DISHES:
        res = await db.execute(select(FoodItem).where(FoodItem.name == dp.name))
        fi = res.scalar_one_or_none()
        if fi is None:
            fi = FoodItem(
                name=dp.name,
                category=dp.category,
                default_portion_grams=dp.default_portion_grams,
                avg_cost_per_kg_inr=dp.avg_cost_per_kg_inr,
                water_liters_per_kg=dp.water_liters_per_kg,
                co2_kg_per_kg=dp.co2_kg_per_kg,
                is_veg=dp.is_veg,
                active=True,
            )
            db.add(fi)
            await db.flush()
        food_map[dp.name] = fi

    # 5. Tamil Nadu academic calendar (current year & next year)
    today = today_ist()
    cal_dict = build_tn_academic_calendar(today.year)
    cal_dict.update(build_tn_academic_calendar(today.year + 1))
    for ev_date, (ev_type, ev_name) in cal_dict.items():
        res = await db.execute(
            select(AcademicCalendarEvent).where(AcademicCalendarEvent.event_date == ev_date)
        )
        if res.scalar_one_or_none() is None:
            db.add(
                AcademicCalendarEvent(
                    event_date=ev_date,
                    event_type=ev_type,
                    name=ev_name,
                )
            )

    # 6. Hostel Admin accounts (each hostel account IS the staff_admin for that hostel)
    admin_res = await db.execute(select(User).where(User.email == settings.seed_admin_email.lower()))
    admin_a = admin_res.scalar_one_or_none()
    if admin_a is None:
        admin_a = User(
            email=settings.seed_admin_email.lower(),
            password_hash=hash_password(settings.seed_admin_password),
            full_name="Block A Mess Supervisor (Admin)",
            role="staff_admin",
            hostel_id=hostel_a.id,
            is_active=True,
        )
        db.add(admin_a)
        await db.flush()
    elif admin_a.hostel_id is None:
        admin_a.hostel_id = hostel_a.id

    admin_b_email = "admin.b@freduce.edu"
    admin_b_res = await db.execute(select(User).where(User.email == admin_b_email))
    admin_b = admin_b_res.scalar_one_or_none()
    if admin_b is None:
        admin_b = User(
            email=admin_b_email,
            password_hash=hash_password(settings.seed_admin_password),
            full_name="Block B Mess Supervisor (Admin)",
            role="staff_admin",
            hostel_id=hostel_b.id,
            is_active=True,
        )
        db.add(admin_b)
        await db.flush()
    elif admin_b.hostel_id is None:
        admin_b.hostel_id = hostel_b.id

    # 7. Demo student accounts (first 4 match exact validator test roll numbers -> Block A!)
    demo_specs = [
        ("25BCM539", "BCM", 1, "Karthik Subramanian"),
        ("25BDS214", "BDS", 2, "Priya Darshini"),
        ("25BIT421", "BIT", 3, "Aravind Krishnan"),
        ("24BCT101", "BCT", 4, "Divya Bharathi"),
    ]
    all_codes = ["BCM", "BDS", "BCT", "BIT", "CSE", "ECE"]
    for idx, full_name in enumerate(TN_STUDENT_NAMES[4:], start=5):
        code = all_codes[idx % len(all_codes)]
        yr = (idx % 4) + 1
        batch = str(26 - yr).zfill(2)
        roll = f"{batch}{code}{100 + idx}"
        demo_specs.append((roll, code, yr, full_name))

    student_pw_hash = hash_password(settings.seed_student_password)
    students_a: list[User] = []
    students_b: list[User] = []
    for s_idx, (roll, code, yr, full_name) in enumerate(demo_specs):
        target_hostel = hostel_b if s_idx >= 25 else hostel_a
        email = f"{roll.lower()}@freduce.edu"
        res = await db.execute(select(User).where(User.roll_number == roll))
        st = res.scalar_one_or_none()
        if st is None:
            st = User(
                email=email,
                password_hash=student_pw_hash,
                full_name=full_name,
                role="student",
                hostel_id=target_hostel.id,
                roll_number=roll,
                barcode_value=roll,
                course_id=course_map[code].id,
                study_year_id=year_map[yr].id,
                is_active=True,
            )
            db.add(st)
            await db.flush()
        elif st.hostel_id is None:
            st.hostel_id = target_hostel.id

        if st.hostel_id == hostel_b.id:
            students_b.append(st)
        else:
            students_a.append(st)

    await db.commit()

    # 8. Seed 7 past days + today + 6 upcoming days of authentic TN meals per hostel
    meal_templates = {
        "breakfast": [
            ["Idli", "Sambar", "Coconut Chutney", "Medu Vadai"],
            ["Dosa", "Sambar", "Coconut Chutney"],
            ["Ven Pongal", "Sambar", "Coconut Chutney", "Medu Vadai"],
            ["Upma", "Coconut Chutney", "Sambar"],
            ["Poori", "Potato Masala"],
            ["Rava Kichadi", "Coconut Chutney", "Medu Vadai"],
            ["Dosa", "Potato Masala", "Coconut Chutney"],
        ],
        "lunch": [
            ["Rice", "Sambar", "Vegetable Curry", "Curd"],
            ["Rice", "Sambar", "Bitter Gourd Poriyal", "Rasam", "Curd"],
            ["Rice", "Kara Kuzhambu", "Poriyal", "Rasam", "Curd"],
            ["Lemon Rice", "Mor Kuzhambu", "Kootu", "Curd"],
            ["Rice", "Sambar", "Vegetable Curry", "Curd"],
            ["Curd Rice", "Rice", "Sambar", "Poriyal"],
            ["Chicken Biryani", "Curd", "Sambar", "Vegetable Curry"],
        ],
        "dinner": [
            ["Chapathi", "Veg Kurma", "Curd Rice"],
            ["Idli", "Sambar", "Coconut Chutney"],
            ["Dosa", "Sambar", "Coconut Chutney"],
            ["Tomato Rice", "Dal Tadka", "Curd"],
            ["Chapathi", "Dal Tadka", "Curd Rice"],
            ["Fried Rice", "Veg Kurma", "Curd"],
            ["Parotta", "Salna", "Curd Rice"],
        ],
    }

    hostel_seed_contexts = [
        (hostel_a, admin_a, students_a, 1.0),
        (hostel_b, admin_b, students_b, 0.56),
    ]

    for hostel, admin, h_students, scale in hostel_seed_contexts:
        for offset in range(-7, 7):
            mdate = today + timedelta(days=offset)
            dow = mdate.weekday()
            for mtype in ("breakfast", "lunch", "dinner"):
                res = await db.execute(
                    select(Meal).where(
                        Meal.hostel_id == hostel.id,
                        Meal.meal_date == mdate,
                        Meal.meal_type == mtype,
                    )
                )
                existing = res.scalar_one_or_none()
                if existing is not None:
                    continue

                dishes = meal_templates[mtype][dow]
                avg_g = round(sum(food_map[d].default_portion_grams for d in dishes) / len(dishes))
                is_special = (mtype in ("lunch", "dinner") and dow == 6)
                deadline = default_deadline_utc(mdate)
                # Keep today's dinner open for interactive demo responses!
                if offset == 0 and mtype == "dinner":
                    from app.core.timezone import now_utc
                    deadline = now_utc() + timedelta(hours=3)

                meal = Meal(
                    hostel_id=hostel.id,
                    meal_date=mdate,
                    meal_type=mtype,
                    menu_name=" + ".join(dishes),
                    average_portion_grams=avg_g,
                    response_deadline=deadline,
                    is_special_menu=is_special,
                )
                db.add(meal)
                await db.flush()

                meal_items: list[MealItem] = []
                for dname in dishes:
                    fi = food_map[dname]
                    mi = MealItem(
                        meal_id=meal.id,
                        food_item_id=fi.id,
                        portion_grams=fi.default_portion_grams,
                    )
                    db.add(mi)
                    await db.flush()
                    meal_items.append(mi)

                # Seed realistic student responses
                for st in h_students:
                    if offset > 1 and rng.random() < 0.35:
                        continue
                    for mi in meal_items:
                        dname = next(k for k, v in food_map.items() if v.id == mi.food_item_id)
                        opt_in_p = 0.55 if dname in ("Upma", "Bitter Gourd Poriyal", "Kootu") else 0.85
                        if offset < 0 or offset <= 1:
                            db.add(
                                FoodResponse(
                                    meal_item_id=mi.id,
                                    user_id=st.id,
                                    wants_food=(rng.random() < opt_in_p),
                                )
                            )

                await db.commit()
                await db.refresh(meal)

                # For past 7 days: seed verified barcode scans + dish-level waste logs
                if offset < 0:
                    total_prep_p = total_serv_p = total_wast_p = 0.0
                    total_p_kg = total_c_kg = total_w_kg = 0.0
                    for st in h_students:
                        if rng.random() < 0.78:
                            db.add(
                                MealAttendanceScan(
                                    meal_id=meal.id,
                                    user_id=st.id,
                                    barcode_value=st.barcode_value or st.roll_number or "",
                                    scan_status=rng.choice(
                                        ["declared_yes_attended", "declared_yes_attended", "declared_no_walkin", "unannounced_walkin"]
                                    ),
                                    scan_source="hid_scanner",
                                    scanned_by=admin.id,
                                )
                            )

                    # Scale portions proportionally to hostel enrolled strength
                    raw_att = rng.randint(560, 710) if dow < 5 else rng.randint(470, 580)
                    base_att = max(50, int(round(raw_att * scale)))
                    wl = WasteLog(
                        meal_id=meal.id,
                        prepared_portions=0,
                        served_portions=0,
                        wasted_portions=0,
                        actual_attendance_count=base_att,
                        notes=f"Historical hostel mess record ({hostel.hostel_code} seeded demo).",
                        logged_by=admin.id,
                    )
                    db.add(wl)
                    await db.flush()

                    for mi in meal_items:
                        fi = food_map[next(k for k, v in food_map.items() if v.id == mi.food_item_id)]
                        is_high_waste = fi.name in ("Upma", "Rava Kichadi", "Bitter Gourd Poriyal", "Kootu", "Poriyal")
                        take_rate = rng.uniform(0.55, 0.72) if is_high_waste else rng.uniform(0.82, 0.95)
                        waste_pct = rng.uniform(0.16, 0.27) if is_high_waste else rng.uniform(0.04, 0.11)
                        serv = round(base_att * take_rate)
                        prep = round(serv / (1.0 - waste_pct))
                        wast = max(0, prep - serv)
                        p_kg = prep * mi.portion_grams / 1000.0
                        c_kg = serv * mi.portion_grams / 1000.0
                        w_kg = wast * mi.portion_grams / 1000.0

                        total_prep_p += prep
                        total_serv_p += serv
                        total_wast_p += wast
                        total_p_kg += p_kg
                        total_c_kg += c_kg
                        total_w_kg += w_kg
                        db.add(
                            WasteLogItem(
                                waste_log_id=wl.id,
                                meal_item_id=mi.id,
                                food_item_id=fi.id,
                                prepared_portions=prep,
                                served_portions=serv,
                                wasted_portions=wast,
                                prepared_kg=round(p_kg, 3),
                                consumed_kg=round(c_kg, 3),
                                wasted_kg=round(w_kg, 3),
                            )
                        )

                    wl.prepared_portions = total_prep_p
                    wl.served_portions = total_serv_p
                    wl.wasted_portions = total_wast_p
                    wl.prepared_kg = round(total_p_kg, 3)
                    wl.consumed_kg = round(total_c_kg, 3)
                    wl.wasted_kg = round(total_w_kg, 3)
                    await db.commit()

    # 9. Train ML model & store champion run metadata
    if run_ml_if_needed:
        if not predictor.load(auto_train_if_missing=False):
            meta = train_and_benchmark(dataset_source="synthetic_tamil_nadu")
            predictor.load(auto_train_if_missing=False)
        else:
            meta = predictor.metadata

        if meta:
            res = await db.execute(
                select(MLModelRun).where(MLModelRun.model_version == meta["champion_version"])
            )
            if res.scalar_one_or_none() is None:
                await db.execute(MLModelRun.__table__.update().values(is_champion=False))
                db.add(
                    MLModelRun(
                        model_version=meta["champion_version"],
                        model_type=meta["model_type"],
                        dataset_source=meta["dataset_source"],
                        training_rows=meta["training_rows_meals"],
                        attendance_mae=meta["attendance_mae"],
                        attendance_rmse=meta["attendance_rmse"],
                        attendance_mape=meta["attendance_mape"],
                        attendance_r2=meta["attendance_r2"],
                        dish_mae=meta["dish_mae"],
                        dish_rmse=meta["dish_rmse"],
                        dish_mape=meta["dish_mape"],
                        dish_r2=meta["dish_r2"],
                        baseline_attendance_mae=meta["baseline_attendance_mae"],
                        baseline_dish_mae=meta["baseline_dish_mae"],
                        feature_importances_json={
                            "attendance": meta.get("attendance_feature_importances", {}),
                            "dish": meta.get("dish_feature_importances", {}),
                        },
                        metrics_json=meta,
                        is_champion=True,
                    )
                )
                await db.commit()

    # Generate forecast snapshots for today's & tomorrow's meals
    upcoming_res = await db.execute(
        select(Meal).where(Meal.meal_date >= today - timedelta(days=2), Meal.meal_date <= today + timedelta(days=1))
    )
    for m in upcoming_res.scalars().all():
        await compute_meal_forecast(db, m, safety_blend=0.35, persist_snapshot=True)


async def main() -> None:
    await init_db_schema()
    async with AsyncSessionLocal() as db:
        await seed_database(db, run_ml_if_needed=True)
    print("Seed completed successfully.")


if __name__ == "__main__":
    asyncio.run(main())
