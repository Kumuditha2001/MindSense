"""
Creates (or logs into) a demo account and submits 30 check-ins, so the
Forecast tab has enough data (needs 30) without tapping through 30 days.

Usage (backend must be running):
    python scripts/seed_demo_checkins.py
    python scripts/seed_demo_checkins.py http://127.0.0.1:8000

Then log in on the app with:  demo@mindsense.test / demo1234
"""
import random
import sys
import requests

BASE = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8000"
EMAIL, PASSWORD = "demo@mindsense.com", "demo1234"

r = requests.post(f"{BASE}/api/patients/signup", json={"name": "Demo Student", "email": EMAIL, "password": PASSWORD}, timeout=30)
if r.status_code != 200:
    r = requests.post(f"{BASE}/api/patients/login", json={"email": EMAIL, "password": PASSWORD}, timeout=30)
r.raise_for_status()
headers = {"Authorization": "Bearer " + r.json()["token"]}

random.seed(7)
for day in range(30):
    stress = max(1, min(10, int(4 + day / 6 + random.uniform(-1.5, 1.5))))  # slowly rising stress
    body = {
        "heart_rate": random.randint(68, 90),
        "sleep_hours": round(random.uniform(5, 8), 1),
        "work_hours": round(random.uniform(6, 11), 1),
        "study_hours": round(random.uniform(6, 11), 1),
        "stress_level": stress,
        "screen_time": round(random.uniform(4, 10), 1),
        "exercise_hours": round(random.uniform(0, 2), 1),
        "sleep_quality": random.randint(2, 4),
        "journal_text": "Busy day with deadlines, feeling a bit tired.",
    }
    requests.post(f"{BASE}/api/health-metrics", json=body, headers=headers, timeout=30).raise_for_status()
    print(f"check-in {day + 1}/30 saved (stress {stress})")

print("Done. Open the app -> Forecast tab.")
