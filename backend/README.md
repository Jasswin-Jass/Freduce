# FReduce Backend (FastAPI + PostgreSQL + Two-Stage ML)

## Quick Start (Local PostgreSQL 17)

1. Create the PostgreSQL database (once):
   ```powershell
   psql -U postgres -c "CREATE DATABASE freduce;"
   ```
2. Copy `.env.example` to `.env` and set your PostgreSQL password in `DATABASE_URL`:
   ```powershell
   Copy-Item .env.example .env
   ```
3. Install dependencies (if using a fresh virtualenv):
   ```powershell
   pip install -r requirements.txt
   ```
4. Train & benchmark the Tamil Nadu hostel ML models (already creates `app/ml/artifacts/`):
   ```powershell
   python -m app.ml.train
   ```
5. Create schema & seed authentic Tamil Nadu courses, dishes, calendar, hostels, demo accounts, barcode scans, and waste logs:
   ```powershell
   python -m app.seed
   ```
   (Or run Alembic migrations after generating/applying: `alembic revision --autogenerate -m "init"` and `alembic upgrade head`.)
   - **Upgrading an existing database (pre-multi-hostel)?** Run the idempotent migration script first, then re-run `python -m app.seed` to add the Block B demo hostel if desired:
     ```powershell
     python -m app.migrate_multi_hostel
     ```
     This safely creates `hostels`, adds nullable `hostel_id` columns & indexes to `users` and `meals`, backfills existing records to the default hostel (`BLK-A`), and updates the `meals` unique constraint to `(hostel_id, meal_date, meal_type)`.
6. Start the FastAPI server:
   ```powershell
   uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
   ```
   Open interactive docs at `http://localhost:8000/docs`.

## Demo Credentials (seeded by `python -m app.seed`)
- **Block A - Men's Hostel (`BLK-A`) Admin**: `admin@freduce.edu` / `Admin@123`
- **Block B - Women's Hostel (`BLK-B`) Admin**: `admin.b@freduce.edu` / `Admin@123`
- **Students**: `25bcm539@freduce.edu`, `25bds214@freduce.edu`, `25bit421@freduce.edu`, `24bct101@freduce.edu` / `Student@123`
  - College ID card barcodes match the uppercase roll numbers (e.g., `25BCM539`).
  - You can also register new college hostel accounts from `/register-hostel` (`POST /api/auth/register-hostel`).

## Run Tests
```powershell
pytest -v
```
