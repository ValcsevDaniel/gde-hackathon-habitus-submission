#!/usr/bin/env python3
"""
seed_demo_data.py
Generates 30 days of realistic demo data for Habitus (Daniel, 22).

Narrative arc:
  Days 1–10  — burnout phase: poor sleep, low mood, elevated BP, bad diet
  Days 11–15 — wake-up call: BP spike, starts tracking more carefully
  Days 16–20 — intentional change: earlier nights, walks, more water
  Days 21–30 — recovery: consistent improvement, BP normalising, mood up

Usage:
  python3 seed_demo_data.py              # auto-detects simulator DB
  python3 seed_demo_data.py /path/to/habitus.sqlite3   # explicit path
"""

import sqlite3, uuid, sys, subprocess, os, datetime, math, random

# ── 1. Locate the database ──────────────────────────────────────────────────

def find_db() -> str:
    # Try explicit arg first
    if len(sys.argv) > 1 and os.path.exists(sys.argv[1]):
        return sys.argv[1]

    # mdfind on macOS
    try:
        result = subprocess.run(
            ["mdfind", "-name", "habitus.sqlite3"],
            capture_output=True, text=True, timeout=10
        )
        lines = [l.strip() for l in result.stdout.splitlines() if l.strip() and "Simulator" in l]
        if lines:
            print(f"✅ Found DB: {lines[0]}")
            return lines[0]
    except Exception:
        pass

    # Walk known simulator root
    sim_root = os.path.expanduser(
        "~/Library/Developer/CoreSimulator/Devices"
    )
    for root, dirs, files in os.walk(sim_root):
        for f in files:
            if f == "habitus.sqlite3":
                p = os.path.join(root, f)
                print(f"✅ Found DB: {p}")
                return p

    raise FileNotFoundError(
        "Could not locate habitus.sqlite3. "
        "Run the app in the simulator first, then re-run this script, "
        "or pass the DB path as the first argument."
    )

# ── 2. Date helpers ────────────────────────────────────────────────────────

BASE = datetime.datetime(2026, 2, 27, 22, 0, 0)  # today = day 0

def day_offset(n: int) -> datetime.datetime:
    """Day N days ago."""
    return BASE - datetime.timedelta(days=n)

def sql_dt(dt: datetime.datetime) -> str:
    return dt.strftime("%Y-%m-%d %H:%M:%S")

def iso_dt(dt: datetime.datetime) -> str:
    return dt.strftime("%Y-%m-%dT%H:%M:%S+00:00")

def uid() -> str:
    return str(uuid.uuid4()).upper()

# ── 3. Arc helpers ─────────────────────────────────────────────────────────

def lerp(a, b, t):
    return a + (b - a) * t

def arc_t(day_ago: int) -> float:
    """0.0 = day 30 ago (worst), 1.0 = today (best)."""
    return 1.0 - day_ago / 29.0

def jitter(val, spread=0.8):
    return val + random.uniform(-spread, spread)

def clamp(val, lo, hi):
    return max(lo, min(hi, val))

# ── 4. Seed function ─────────────────────────────────────────────────────

def seed(db_path: str):
    random.seed(42)  # reproducible
    con = sqlite3.connect(db_path)
    cur = con.cursor()

    # Wipe ALL data unconditionally so test entries don't mix with demo data
    print("🧹 Wiping all existing data…")
    tables = [
        "soap_notes", "medical_entities", "events", "symptoms",
        "stool_records", "urine_records", "blood_sugar_records",
        "blood_pressure_records", "activity_records", "vitamin_records",
        "fluid_records", "meals", "medication_records", "menstruation_records",
        "sleep_records", "weight_records", "moods", "sessions"
    ]
    for tbl in tables:
        cur.execute(f"DELETE FROM {tbl};")
    con.commit()

    print("🌱 Seeding 30 days of demo data for Daniel, 22…")

    # Transcripts per phase
    TRANSCRIPTS = {
        "burnout": [
            "Feeling exhausted again, barely got 5 hours last night. Had a coffee and energy drink just to get through my morning lecture. [demo]",
            "Rough day, skipped breakfast, grabbed a burger for lunch. Headache came back around 4pm, took ibuprofen. [demo]",
            "So tired. Can't focus on studying. Had two energy drinks. Ate instant noodles for dinner again. [demo]",
            "Stayed up until 2am finishing an assignment. Slept about 4 hours. Mood is really low. [demo]",
        ],
        "wake_up": [
            "Checked my blood pressure on the campus health machine — it was 148 over 96. That scared me. Going to try and sort this out. [demo]",
            "Didn't sleep well again. Head hurts a lot. I need to actually track what I'm eating and drinking. [demo]",
        ],
        "change": [
            "Tried to go to bed earlier tonight, managed to sleep about 6.5 hours. Felt slightly better this morning. Had porridge for breakfast. [demo]",
            "Went for a 30 minute walk after lectures. Drank more water today, about 1.5 litres. Mood is a bit better, maybe a 6 out of 10. [demo]",
            "Slept 7 hours! Woke up once but fell back asleep. Had a proper lunch — chicken, rice, salad. Starting to feel like myself again. [demo]",
        ],
        "recovery": [
            "Great day. Went for a run this morning, 20 minutes. Slept 8 hours last night. Mood is good, around 8 out of 10. Blood pressure was 120 over 78, that's normal right? [demo]",
            "Consistent week. Sleep has been good, 7.5 to 8 hours each night. Drinking about 2 litres of water. Energy is back! [demo]",
            "Best I've felt in weeks. Went to the gym, had a healthy dinner. Mood is solid 8, slept well, no headaches. [demo]",
        ],
    }

    def pick_transcript(day_ago):
        if day_ago > 20:
            return random.choice(TRANSCRIPTS["burnout"])
        elif day_ago > 15:
            return random.choice(TRANSCRIPTS["wake_up"])
        elif day_ago > 10:
            return random.choice(TRANSCRIPTS["change"])
        else:
            return random.choice(TRANSCRIPTS["recovery"])

    inserted_sessions = 0

    for day_ago in range(30, -1, -1):  # 30 days ago → today
        t = arc_t(day_ago)                # 0.0 = worst, 1.0 = best
        dt = day_offset(day_ago)

        # ── Session ──────────────────────────────────────────────────────
        sess_id = uid()
        sess_ts  = sql_dt(dt.replace(hour=20, minute=30))  # logged in evening
        transcript = pick_transcript(day_ago)

        cur.execute("""
            INSERT OR IGNORE INTO sessions
                (id, timestamp, transcript, input_type, duration_seconds, status, created_at)
            VALUES (?, ?, ?, 'voice', ?, 'completed', ?)
        """, (sess_id, sess_ts, transcript, random.uniform(30, 120), sess_ts))

        # ── Mood ─────────────────────────────────────────────────────────
        # Arc: 3.5 (burnout) → 8.5 (recovery), noisy
        mood_base = lerp(3.5, 8.5, t)
        mood = int(clamp(round(jitter(mood_base, 1.2)), 1, 10))
        mood_note = f"Feeling {['terrible','low','not great','okay','decent','decent','good','good','great','amazing'][mood-1]}. [demo]"
        cur.execute("""
            INSERT INTO moods (id, session_id, score, logged_at, notes, created_at)
            VALUES (?, ?, ?, ?, ?, ?)
        """, (uid(), sess_id, mood, iso_dt(dt.replace(hour=20)), mood_note, sess_ts))

        # ── Sleep ─────────────────────────────────────────────────────────
        # Arc: 4.5h (burnout) → 8h (recovery)
        sleep_h = lerp(4.5, 8.0, t)
        sleep_h = clamp(jitter(sleep_h, 0.7), 3.5, 9.5)
        sleep_start = dt.replace(hour=2, minute=0) - datetime.timedelta(hours=sleep_h)
        sleep_end   = dt.replace(hour=2, minute=0)
        wake_count  = int(clamp(round(lerp(3, 0.5, t) + random.uniform(-1, 1)), 0, 5))
        restedness  = int(clamp(round(lerp(3, 8, t) + random.uniform(-1, 1)), 1, 10))
        cur.execute("""
            INSERT INTO sleep_records
                (id, session_id, sleep_from, sleep_to, wake_count, restedness, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?)
        """, (uid(), sess_id,
              iso_dt(sleep_start), iso_dt(sleep_end),
              wake_count, restedness, sess_ts))

        # ── Weight ────────────────────────────────────────────────────────
        # Every 3 days; slight downward trend as lifestyle improves
        if day_ago % 3 == 0:
            weight_kg = round(lerp(75.2, 73.8, t) + random.uniform(-0.3, 0.3), 1)
            cur.execute("""
                INSERT INTO weight_records (id, session_id, kg, measured_at, created_at)
                VALUES (?, ?, ?, ?, ?)
            """, (uid(), sess_id, weight_kg, iso_dt(dt.replace(hour=8)), sess_ts))

        # ── Blood Pressure ─────────────────────────────────────────────
        # Arc: systole 145→118, diastole 95→76; with spike at day 15
        if day_ago % 2 == 0:
            if day_ago == 15:  # the scary spike
                sys, dia = 148, 96
            else:
                sys = int(clamp(round(lerp(143, 118, t) + random.uniform(-4, 4)), 110, 155))
                dia = int(clamp(round(lerp(93, 76, t) + random.uniform(-3, 3)), 68, 100))
            cur.execute("""
                INSERT INTO blood_pressure_records
                    (id, session_id, systole, diastole, measured_at, created_at)
                VALUES (?, ?, ?, ?, ?, ?)
            """, (uid(), sess_id, sys, dia, iso_dt(dt.replace(hour=9)), sess_ts))

        # ── Blood Sugar ────────────────────────────────────────────────
        # Every 3 days; stays normal-ish, slight dip and recover
        if day_ago % 3 == 0:
            bs = round(lerp(5.8, 5.1, t) + random.uniform(-0.3, 0.3), 1)
            bs = clamp(bs, 4.0, 7.0)
            cur.execute("""
                INSERT INTO blood_sugar_records
                    (id, session_id, mmol_l, measured_at, created_at)
                VALUES (?, ?, ?, ?, ?)
            """, (uid(), sess_id, bs, iso_dt(dt.replace(hour=9)), sess_ts))

        # ── Meals ─────────────────────────────────────────────────────
        MEALS = {
            "burnout": [
                ("Energy drink", 110, 0, 27, 0, 0, 0),
                ("Instant ramen noodles", 380, 9, 72, 4, 6, 2),
                ("Burger and fries", 850, 35, 95, 8, 40, 15),
            ],
            "change": [
                ("Porridge with banana", 320, 9, 58, 12, 5, 1),
                ("Chicken rice and salad", 520, 38, 55, 4, 10, 2),
                ("Pasta with tomato sauce", 480, 16, 82, 8, 8, 1),
            ],
            "recovery": [
                ("Eggs and wholegrain toast", 380, 24, 38, 3, 12, 3),
                ("Grilled chicken with vegetables", 450, 42, 28, 6, 12, 2),
                ("Greek yogurt and fruit", 260, 18, 34, 22, 4, 1),
            ],
        }
        phase = "burnout" if day_ago > 15 else ("change" if day_ago > 10 else "recovery")
        for meal_name, cal, pro, carbs, sug, fat, sat in MEALS[phase]:
            meal_hour = random.choice([8, 13, 19])
            cur.execute("""
                INSERT INTO meals
                    (id, session_id, name, eaten_at, calories, protein_g,
                     carbs_g, sugars_g, fat_g, saturated_fat_g, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, (uid(), sess_id, meal_name,
                  iso_dt(dt.replace(hour=meal_hour)),
                  cal, pro, carbs, sug, fat, sat, sess_ts))

        # ── Fluids ──────────────────────────────────────────────────────
        # Arc: 700ml (burnout) → 2100ml (recovery) per day
        fluid_total_ml = lerp(700, 2100, t)
        # Split into water + coffee/energy drink
        n_fluids = 2 if day_ago > 15 else random.choice([3, 4])
        water_per = fluid_total_ml * 0.7 / max(n_fluids - 1, 1)
        for i in range(n_fluids):
            ftype = "water" if i < n_fluids - 1 else ("energy drink" if day_ago > 15 else "coffee")
            fml = round(water_per if i < n_fluids - 1 else fluid_total_ml * 0.3)
            fhour = 8 + i * 3
            cur.execute("""
                INSERT INTO fluid_records
                    (id, session_id, type, amount_ml, consumed_at, created_at)
                VALUES (?, ?, ?, ?, ?, ?)
            """, (uid(), sess_id, ftype, fml, iso_dt(dt.replace(hour=fhour)), sess_ts))

        # ── Activity ────────────────────────────────────────────────────
        # Burnout: barely any; recovery: 4-5 days per week
        activity_prob = lerp(0.1, 0.75, t)
        if random.random() < activity_prob:
            acts = [("Walking", 30, 4, 120), ("Running", 20, 7, 200),
                    ("Gym workout", 45, 7, 300), ("Cycling", 40, 6, 260),
                    ("Swimming", 45, 6, 280)]
            act_name, dur, intensity, cals = random.choice(acts)
            # more intense activities in recovery
            if day_ago > 15:
                act_name, dur, intensity, cals = "Walking", 25, 3, 90
            cur.execute("""
                INSERT INTO activity_records
                    (id, session_id, name, duration_min, performed_at,
                     intensity, calories_burned, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """, (uid(), sess_id, act_name, dur,
                  iso_dt(dt.replace(hour=17)), intensity, cals, sess_ts))

        # ── Vitamins (recovery phase) ───────────────────────────────────
        if day_ago <= 15 and day_ago % 2 == 0:
            cur.execute("""
                INSERT INTO vitamin_records (id, session_id, name, taken_at, created_at)
                VALUES (?, ?, ?, ?, ?)
            """, (uid(), sess_id, "Vitamin D3", iso_dt(dt.replace(hour=8)), sess_ts))

        # ── Urine (hydration proxy) ─────────────────────────────────────
        # Color score: 8 (dehydrated, burnout) → 3 (well hydrated, recovery)
        color = int(clamp(round(lerp(8, 3, t) + random.uniform(-1, 1)), 1, 10))
        cur.execute("""
            INSERT INTO urine_records (id, session_id, logged_at, color_score, created_at)
            VALUES (?, ?, ?, ?, ?)
        """, (uid(), sess_id, iso_dt(dt.replace(hour=14)), color, sess_ts))

        # ── Symptoms (headaches during burnout, tapering off) ──────────
        headache_prob = lerp(0.6, 0.05, t)
        if random.random() < headache_prob:
            severity = int(clamp(round(lerp(7, 3, t) + random.uniform(-1.5, 1.5)), 1, 10))
            cur.execute("""
                INSERT INTO symptoms
                    (id, session_id, timestamp, name, severity, duration, body_area, created_at)
                VALUES (?, ?, ?, 'Headache', ?, '2-3 hours', 'Head', ?)
            """, (uid(), sess_id, sql_dt(dt.replace(hour=15)), severity, sess_ts))

        # ── SOAP note ──────────────────────────────────────────────────
        phase_label = ("burnout" if day_ago > 15
                       else "improving" if day_ago > 8 else "recovering")
        cur.execute("""
            INSERT INTO soap_notes
                (id, session_id, subjective, objective_json, assessment, plan_json, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?)
        """, (uid(), sess_id, transcript,
              f'[{{"label":"Mood","value":"{mood}/10","icon":"face.smiling.fill"}}]',
              f"Health diary entry — {phase_label} phase. Mood {mood}/10.",
              '["Continue tracking daily","Review trends in Insights tab"]',
              sess_ts))

        inserted_sessions += 1

    con.commit()
    con.close()
    print(f"✅ Done! Seeded {inserted_sessions} sessions across 30 days.")
    print("   Build & run the app → open Insights → select '30D' to see all charts.")
    print("   Then open the AI chat and ask: 'Is there a link between my sleep and my mood?'")

if __name__ == "__main__":
    db = find_db()
    seed(db)
