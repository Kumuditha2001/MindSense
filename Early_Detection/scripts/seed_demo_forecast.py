"""Adds 35 demo daily check-ins to YOUR account in the Early Detection backend
so the 30/60/90-day forecast shows on the Home page.

Run ONCE while the Early Detection backend is running (port 8001).
It creates the account first if it does not exist yet.
"""
import random
import sys

import requests

BASE = "http://127.0.0.1:8001"
NAME = "yasiru"
EMAIL = "yasiru@gmail.com"
PASSWORD = "123456"
DAYS = 35  # the forecast needs at least 30


def say(message):
    print(message, flush=True)


def get_token():
    r = requests.post(
        f"{BASE}/api/patients/login",
        json={"email": EMAIL, "password": PASSWORD},
        timeout=60,
    )
    if r.status_code == 200:
        say(f"Logged in as {EMAIL}.")
        return r.json()["token"]
    say(f"Login said {r.status_code}, creating the account instead...")
    r = requests.post(
        f"{BASE}/api/patients/signup",
        json={"name": NAME, "email": EMAIL, "password": PASSWORD},
        timeout=60,
    )
    if r.status_code == 200:
        say(f"Account created for {EMAIL}.")
        return r.json()["token"]
    say(f"Could not log in or sign up: {r.status_code} {r.text}")
    sys.exit(1)


def main():
    say("Checking that the Early Detection backend is reachable...")
    try:
        requests.get(f"{BASE}/", timeout=10)
    except requests.exceptions.RequestException as error:
        say(f"Backend not reachable at {BASE}: {error}")
        sys.exit(1)
    say("Backend is up.")

    headers = {"Authorization": "Bearer " + get_token()}

    random.seed(7)
    for day in range(1, DAYS + 1):
        study = round(random.uniform(2, 10), 1)
        deadlines = random.randint(0, 6)
        body = {
            "heart_rate": round(random.uniform(65, 80), 1),
            "sleep_hours": round(random.uniform(4.5, 8.0), 1),
            "study_hours": study,
            "academic_stressors": deadlines,
            "mental_health_score": max(0, min(5, round(random.gauss(3.4, 1.2)))),
            "stress_level": 8 if (study > 8 or deadlines >= 4) else 5,
        }
        r = requests.post(
            f"{BASE}/api/health-metrics", json=body, headers=headers, timeout=60
        )
        if r.status_code != 200:
            say(f"Check-in {day}: save failed: {r.status_code} {r.text}")
            sys.exit(1)
        say(f"Saved check-in {day}/{DAYS}")

    say("Asking the backend for the forecast (this can take a minute)...")
    f = requests.get(f"{BASE}/api/forecast", headers=headers, timeout=300)
    say(f"Forecast status: {f.status_code}")
    if f.status_code == 200:
        d = f.json()
        say(f"Check-ins counted: {d['days_logged']}")
        say(f"In 30 days: {d['day_30_category']}")
        say(f"In 60 days: {d['day_60_category']}")
        say(f"In 90 days: {d['day_90_category']}")
    else:
        say(f.text)


if __name__ == "__main__":
    main()