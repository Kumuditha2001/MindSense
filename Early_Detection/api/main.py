"""
FastAPI backend for MindSense - Early_Detection

Handles:
  - Signup / Login (simple token-based auth)
  - Saving a patient's daily check-in (heart rate, sleep, study hours, deadlines,
    the automatically estimated mental-state score and stress level)
  - Serving the 30 / 60 / 90 day forecast from the trained global LSTM model

Storage: a local SQLite file by default (see api/local_store.py).
To use Firestore instead, set MINDSENSE_STORAGE=firestore before starting
(see the note at the top of api/firestore_client.py).

Run from the Early_Detection folder:
    python -m uvicorn api.main:app --host 127.0.0.1 --port 8001 --reload --reload-dir api

Then open http://127.0.0.1:8001/docs to test it in the browser.
"""

import datetime
import os
from typing import List, Optional

import joblib
import numpy as np
from fastapi import FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, EmailStr, Field
from tensorflow.keras.models import load_model

from . import auth_utils

STORAGE_NAME = "firestore" if os.environ.get("MINDSENSE_STORAGE", "").strip().lower() == "firestore" else "local"
if STORAGE_NAME == "firestore":
    from . import firestore_client as db
else:
    from . import local_store as db

# ---------------------------------------------------------------------------
# Config - must match notebook 3 exactly
# ---------------------------------------------------------------------------
LOOK_BACK = 30
HORIZON = 90
MH_ORDER = ['Normal', 'Mild Stress', 'Moderate Stress', 'Severe Stress', 'Anxiety', 'Depression']

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODEL_PATH = os.path.join(BASE_DIR, "models", "model_lstm_global.keras")
SCALER_PATH = os.path.join(BASE_DIR, "models", "scaler.save")

app = FastAPI(title="MindSense Early Detection API")

# Lets the Flutter web app (Chrome) call this backend.
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)

model = None
scaler = None


@app.on_event("startup")
def startup():
    global model, scaler
    try:
        model = load_model(MODEL_PATH)
        scaler = joblib.load(SCALER_PATH)
        print("Forecast model and scaler loaded successfully.")
    except Exception as error:
        print(f"WARNING: could not load the forecast model: {error}")
    print(f"Storage mode: {STORAGE_NAME}")


# ---------------------------------------------------------------------------
# Auth helper - reads "Authorization: Bearer <token>" and returns patient_id
# ---------------------------------------------------------------------------
def get_current_patient_id(authorization: Optional[str] = Header(None)) -> str:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing or invalid Authorization header")

    token = authorization.split(" ", 1)[1]
    token_doc = db.get_document(f"auth_tokens/{token}")

    if token_doc is None:
        raise HTTPException(status_code=401, detail="Invalid or expired token")
    return token_doc["patient_id"]


# ---------------------------------------------------------------------------
# Schemas
# ---------------------------------------------------------------------------
class SignupRequest(BaseModel):
    name: str
    email: EmailStr
    password: str = Field(..., min_length=6)


class LoginRequest(BaseModel):
    email: EmailStr
    password: str


class AuthResponse(BaseModel):
    token: str
    patient_id: str
    name: str
    member_since: str


class HealthMetricRequest(BaseModel):
    heart_rate: float
    sleep_hours: float
    study_hours: float
    academic_stressors: int
    # Estimated automatically by the app from the check-in numbers (and the optional mood).
    # This is the value that feeds the forecasting model.
    mental_health_score: int = Field(
        ..., ge=0, le=5,
        description="0=Normal, 1=Mild Stress, 2=Moderate Stress, 3=Severe Stress, 4=Anxiety, 5=Depression"
    )
    # Estimated stress on a 1-10 scale (2 = Low, 5 = Medium, 8 = High).
    stress_level: Optional[int] = Field(None, ge=1, le=10)


class ForecastResponse(BaseModel):
    forecast_scores: List[float]
    day_30_category: str
    day_60_category: str
    day_90_category: str
    days_logged: int


# ---------------------------------------------------------------------------
# Auth endpoints
# ---------------------------------------------------------------------------
@app.post("/api/patients/signup", response_model=AuthResponse)
def signup(req: SignupRequest):
    existing = db.query_collection("patients", field="email", value=req.email, limit=1)
    if existing:
        raise HTTPException(status_code=400, detail="An account with this email already exists")

    pw_hash, salt = auth_utils.hash_password(req.password)
    member_since = datetime.date.today().isoformat()

    patient = db.create_document("patients", {
        "name": req.name,
        "email": req.email,
        "password_hash": pw_hash,
        "salt": salt,
        "member_since": member_since,
    })
    patient_id = patient["id"]

    token = auth_utils.generate_token()
    db.create_document("auth_tokens", {"patient_id": patient_id}, doc_id=token)

    return AuthResponse(token=token, patient_id=patient_id, name=req.name, member_since=member_since)


@app.post("/api/patients/login", response_model=AuthResponse)
def login(req: LoginRequest):
    matches = db.query_collection("patients", field="email", value=req.email, limit=1)

    if not matches:
        raise HTTPException(status_code=401, detail="Invalid email or password")

    patient = matches[0]
    if not auth_utils.verify_password(req.password, patient["salt"], patient["password_hash"]):
        raise HTTPException(status_code=401, detail="Invalid email or password")

    token = auth_utils.generate_token()
    db.create_document("auth_tokens", {"patient_id": patient["id"]}, doc_id=token)

    return AuthResponse(
        token=token, patient_id=patient["id"], name=patient["name"], member_since=patient["member_since"]
    )


# ---------------------------------------------------------------------------
# Daily check-in (the "Check-in" page backend)
# Stored under: patients/{patient_id}/health_metrics
# ---------------------------------------------------------------------------
@app.post("/api/health-metrics")
def save_health_metric(req: HealthMetricRequest, authorization: Optional[str] = Header(None)):
    patient_id = get_current_patient_id(authorization)

    db.create_document(
        "health_metrics",
        {
            "date": datetime.date.today().isoformat(),
            "created_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "heart_rate": req.heart_rate,
            "sleep_hours": req.sleep_hours,
            "study_hours": req.study_hours,
            "academic_stressors": req.academic_stressors,
            "mental_health_score": req.mental_health_score,
            "stress_level": req.stress_level,
        },
        parent=f"patients/{patient_id}",
    )
    return {"status": "saved"}


@app.get("/api/health-metrics")
def get_health_metrics(authorization: Optional[str] = Header(None)):
    patient_id = get_current_patient_id(authorization)
    rows = db.query_collection("health_metrics", parent=f"patients/{patient_id}", order_by="date")
    return {"metrics": rows}


# ---------------------------------------------------------------------------
# Forecast logic
# ---------------------------------------------------------------------------
def score_to_category(score: float) -> str:
    idx = int(round(score))
    idx = max(0, min(idx, len(MH_ORDER) - 1))
    return MH_ORDER[idx]


def recursive_forecast(recent_scores: List[float], horizon: int = HORIZON, look_back: int = LOOK_BACK) -> np.ndarray:
    scaled = scaler.transform(np.array(recent_scores, dtype=float).reshape(-1, 1)).flatten()
    window = list(scaled[-look_back:])

    preds_scaled = []
    for _ in range(horizon):
        x_input = np.array(window[-look_back:]).reshape((1, look_back, 1))
        next_val = float(model.predict(x_input, verbose=0)[0, 0])
        preds_scaled.append(next_val)
        window.append(next_val)

    preds_scaled = np.array(preds_scaled).reshape(-1, 1)
    return scaler.inverse_transform(preds_scaled).flatten()


@app.get("/")
def root():
    return {"message": "MindSense Early Detection API Running", "documentation": "/docs", "storage": STORAGE_NAME}


@app.get("/health")
def health():
    return {"status": "ok", "model_loaded": model is not None, "storage": STORAGE_NAME}


@app.get("/api/forecast", response_model=ForecastResponse)
@app.get("/api/predict", response_model=ForecastResponse)
def forecast(authorization: Optional[str] = Header(None)):
    """30 / 60 / 90 day forecast from the logged-in patient's last 30 daily check-ins."""
    patient_id = get_current_patient_id(authorization)

    if model is None or scaler is None:
        raise HTTPException(status_code=503, detail="Forecast model is not loaded on the server (see server console).")

    rows = db.query_collection("health_metrics", parent=f"patients/{patient_id}", order_by="date")
    scores = [float(r["mental_health_score"]) for r in rows if r.get("mental_health_score") is not None]

    if len(scores) < LOOK_BACK:
        raise HTTPException(
            status_code=400,
            detail=f"Need at least {LOOK_BACK} daily check-ins before a forecast can be made. You have {len(scores)}.",
        )

    result = recursive_forecast(scores[-LOOK_BACK:])
    return ForecastResponse(
        forecast_scores=[float(x) for x in result],
        day_30_category=score_to_category(result[29]),
        day_60_category=score_to_category(result[59]),
        day_90_category=score_to_category(result[89]),
        days_logged=len(scores),
    )