from contextlib import asynccontextmanager
from fastapi import FastAPI, HTTPException, Request, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy.exc import IntegrityError

from app.config import get_settings
from app.ml.predictor import predictor
from app.routers import attendance, auth, meals, predictions, reference, responses, students, waste

settings = get_settings()


@asynccontextmanager
async def lifespan(app: FastAPI):
    # Load champion ML model on startup (does not block if not yet trained)
    loaded = predictor.load(auto_train_if_missing=False)
    app.state.ml_loaded = loaded
    yield


app = FastAPI(
    title=settings.app_name,
    version=settings.app_version,
    description=(
        "FReduce Hostel Food Waste Reduction & Demand Forecasting API — "
        "Predict. Prepare. Reduce. Powered by PostgreSQL, barcode verification, "
        "and a two-stage Tamil Nadu demand forecasting ML pipeline."
    ),
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origin_list,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.exception_handler(IntegrityError)
async def integrity_exception_handler(request: Request, exc: IntegrityError):
    msg = str(exc.orig).lower() if exc.orig else str(exc).lower()
    if "roll_number" in msg or "barcode_value" in msg:
        detail = "A profile with this roll number or barcode already exists."
    elif "email" in msg:
        detail = "An account with this email already exists."
    elif "hostel_code" in msg or "uq_hostels_code" in msg:
        detail = "A hostel with this hostel code already exists."
    elif "uq_meals_hostel_date_type" in msg or "uq_meals_date_type" in msg:
        detail = "A meal of this type already exists on this date for your hostel."
    elif "uq_attendance_meal_user" in msg:
        detail = "Attendance for this student has already been recorded for this meal."
    elif "waste_logs" in msg:
        detail = "A waste log has already been recorded for this meal."
    else:
        detail = "A record with conflicting information already exists."
    return JSONResponse(status_code=status.HTTP_409_CONFLICT, content={"detail": detail})


@app.exception_handler(HTTPException)
async def http_exception_handler(request: Request, exc: HTTPException):
    return JSONResponse(status_code=exc.status_code, content={"detail": exc.detail})


@app.get("/health", tags=["Health"])
async def health_check():
    return {
        "status": "ok",
        "app": settings.app_name,
        "version": settings.app_version,
        "ml_loaded": predictor.is_loaded,
        "model_version": predictor.metadata.get("champion_version") if predictor.is_loaded else None,
        "dataset_source": predictor.metadata.get("dataset_source") if predictor.is_loaded else None,
    }


API_PREFIX = "/api"
app.include_router(auth.router, prefix=API_PREFIX)
app.include_router(students.router, prefix=API_PREFIX)
app.include_router(reference.router, prefix=API_PREFIX)
app.include_router(meals.router, prefix=API_PREFIX)
app.include_router(responses.router, prefix=API_PREFIX)
app.include_router(attendance.router, prefix=API_PREFIX)
app.include_router(waste.router, prefix=API_PREFIX)
app.include_router(predictions.router, prefix=API_PREFIX)
