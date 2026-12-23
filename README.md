# FReduce — Hostel Food Waste Reduction & Demand Forecasting Platform

*Predict. Prepare. Reduce.*

Full-stack platform combining a **Flutter** frontend, a **FastAPI + PostgreSQL** backend (self-contained JWT auth), **ID-card barcode attendance verification**, **dish-level waste & SDG 12 sustainability analytics**, and a **two-stage Tamil Nadu demand forecasting ML pipeline**.

## Tech Stack
- **Frontend**: Flutter `3.50.4` / Dart `3.14.4`, Riverpod, GoRouter, `fl_chart`, `http`, `flutter_secure_storage`, `barcode_widget`, `mobile_scanner`.
- **Backend**: FastAPI, SQLAlchemy 2.0 (async), Alembic, PostgreSQL 17 (`asyncpg`), `bcrypt`, `python-jose` (HS256 JWT + rotating refresh tokens).
- **ML Pipeline**: `scikit-learn` (`HistGradientBoostingRegressor` + `Ridge` + `Quantile p85` safety margin), `pandas`, `numpy`, `joblib`, trained on a 1-year Tamil Nadu 800-student hostel synthetic dataset.

## Running the Backend (PostgreSQL 17)
See [backend/README.md](backend/README.md):
```powershell
cd backend
psql -U postgres -c "CREATE DATABASE freduce;"
Copy-Item .env.example .env  # set your PostgreSQL password in DATABASE_URL
python -m app.ml.train
python -m app.seed
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

## Running the Flutter Frontend
```powershell
flutter pub get
flutter run --dart-define=API_BASE_URL=http://localhost:8000/api
```
*(Use `http://10.0.2.2:8000/api` on Android Emulator, or `http://<YOUR_PC_LAN_IP>:8000/api` on a physical device.)*

## Verification & Tests
- Backend E2E API + ML + Barcode + Waste tests:
  ```powershell
  cd backend
  pytest -v
  ```
- Flutter static analysis & widget/unit tests:
  ```powershell
  flutter analyze
  flutter test
  ```

## Demo Credentials (seeded)
- **Admin / Kitchen**: `admin@freduce.edu` / `Admin@123`
- **Student**: `25bcm539@freduce.edu` / `Student@123` (ID card barcode: `25BCM539`)
