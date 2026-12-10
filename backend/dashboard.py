"""
สรุปการกินและการแจ้งเตือนสำหรับ Dashboard (คำนวณล้วน ไม่แตะฐานข้อมูล ทดสอบได้)

เกณฑ์และที่มา
- ลดน้ำหนักไม่ควรเกิน 1 กก./สัปดาห์ และไม่ควรกินต่ำกว่า BMR:
  เครื่องมือวางแผนลดน้ำหนัก Nutrition ai+ สำนักโภชนาการ กรมอนามัย
  (สอดคล้องกับ CDC: ลด 0.5-1 กก. (1-2 ปอนด์)/สัปดาห์ มีโอกาสรักษาน้ำหนักได้ระยะยาว)
- 7,700 kcal = น้ำหนัก 1 กก.: ใช้ในเครื่องมือเดียวกัน
- ขั้นต่ำ 1,200 kcal (หญิง) / 1,500 kcal (ชาย): 2013 AHA/ACC/TOS Obesity Guideline (nutrition.MIN_CALORIES)
- แคลอรี่สุทธิ = กิน - เผาผลาญจากการออกกำลังกาย (exercise.py) ใช้เทียบกับเป้า
  ส่วนเกณฑ์ "กินน้อยเกินไป" ใช้แคลอรี่ที่กินจริง ไม่หักการออกกำลังกาย
- ออกกำลังกายแต่กินไม่พอ: IOC consensus statement on REDs (2018, 2023; Br J Sports Med 2023;57:1073-97)
  Energy Availability (EA) = (กิน - เผาผลาญจากออกกำลังกาย) / Fat-free mass (กก.)
  EA < 30 kcal/kg FFM/วัน = หลายระบบในร่างกายทำงานผิดปกติ
  FFM ประมาณจากสูตร Janmahasatian S, et al. Clin Pharmacokinet 2005;44(10):1051-65
- ทีมกำหนดเอง (รออาจารย์ยืนยัน): กินเกินเป้าเกิน 10%, น้ำหนักขึ้นเกิน 0.5 กก./สัปดาห์,
  ช่วง "พอดี" = เป้า ±10%
"""

from __future__ import annotations

import calendar
from collections import defaultdict
from dataclasses import dataclass
from datetime import date, datetime, timedelta, tzinfo

from nutrition import KCAL_PER_KG, MIN_CALORIES

# อัตราลดน้ำหนัก (กก./สัปดาห์)
# - ไม่เกิน 1 กก. = ปลอดภัย: CDC (1-2 ปอนด์/สัปดาห์), NHS และ NICE CG189 (0.5-1 กก./สัปดาห์)
# - เกิน 1.4 กก. (3 ปอนด์) = อันตราย: NIDDK พบว่าลดเกิน 3 ปอนด์/สัปดาห์ เสี่ยงนิ่วในถุงน้ำดีมากขึ้น
MAX_SAFE_LOSS_KG_PER_WEEK = 1.0
DANGER_LOSS_KG_PER_WEEK = 1.4
FAST_GAIN_KG_PER_WEEK = 0.5     # ทีมกำหนด
ON_TARGET_BAND = 0.10           # ทีมกำหนด: เป้า ±10% ถือว่าพอดี
MIN_DAYS_FOR_ANALYSIS = 3       # ต้องบันทึกอย่างน้อย 3 วันใน 7 วัน ถึงจะเตือนเรื่องการกิน
WEIGHT_WINDOW_DAYS = 28         # ใช้น้ำหนักย้อนหลังไม่เกิน 4 สัปดาห์
MIN_WEIGHT_SPAN_DAYS = 6        # จุดน้ำหนักต้องห่างกันอย่างน้อย 6 วัน ถึงจะคำนวณอัตราได้
MEAL_TYPES = ("breakfast", "lunch", "dinner", "snack")
LOW_EA_KCAL_PER_KG_FFM = 30     # IOC REDs
LOW_EA_ALERT_DAYS = 2           # ทีมกำหนด: เกิดอย่างน้อย 2 วันใน 7 วัน ถึงเตือน (วันเดียวยังไม่ถือว่าอันตราย)
MIN_MEALS_FOR_EA = 2            # ทีมกำหนด: วันที่บันทึกอาหารไม่ถึง 2 มื้อ ไม่นับ (อาจบันทึกไม่ครบ)
TODAY_EA_MIN_BURNED = 500       # ทีมกำหนด: เตือน "วันนี้กินไม่พอ" เมื่อออกกำลังกายตั้งแต่ 500 kcal (กันเตือนตอนเช้าที่ออกนิดเดียว)


@dataclass
class Meal:
    eaten_at: datetime          # มี timezone
    meal_type: str
    food_name: str
    calories: float
    food_name_th: str = ""      # ชื่อไทยจาก foods.food_name_th (ว่าง = ใช้ชื่อคลาส)


def local_day(moment: datetime, tz: tzinfo) -> date:
    return moment.astimezone(tz).date()


def totals_by_day(meals: list[Meal], tz: tzinfo) -> dict[date, float]:
    totals: dict[date, float] = defaultdict(float)
    for m in meals:
        totals[local_day(m.eaten_at, tz)] += m.calories
    return dict(totals)


def classify_day(calories: float, goal: float) -> str:
    """over / under / on_target เทียบกับเป้า ±10%"""
    if calories > goal * (1 + ON_TARGET_BAND):
        return "over"
    if calories < goal * (1 - ON_TARGET_BAND):
        return "under"
    return "on_target"


def _top_foods(meals: list[Meal], key: str, limit: int = 5) -> list[dict]:
    stats: dict[str, dict] = {}
    for m in meals:
        s = stats.setdefault(m.food_name, {"food_name": m.food_name, "food_name_th": m.food_name_th or m.food_name,
                                           "times": 0, "calories": 0.0})
        s["times"] += 1
        s["calories"] += m.calories
    ranked = sorted(stats.values(), key=lambda s: (-s[key], s["food_name"]))
    return [{**s, "calories": round(s["calories"], 2)} for s in ranked[:limit]]


def month_summary(meals: list[Meal], goal: float | None, year: int, month: int,
                  today: date, tz: tzinfo, burned_by_day: dict[date, float] | None = None) -> dict:
    """สรุปเดือน: รวม, เฉลี่ย, วันเกิน/ขาด/พอดี, เมนูยอดนิยม, สัดส่วนตามมื้อ, รายวัน
    วันเกิน/ขาด/พอดี เทียบแคลสุทธิ (กิน - ออกกำลังกาย) ให้ตรงกับการแจ้งเตือนและกราฟ 7 วัน"""
    last_day = calendar.monthrange(year, month)[1]
    first = date(year, month, 1)
    last = date(year, month, last_day)
    end = min(last, today)

    month_meals = [m for m in meals if first <= local_day(m.eaten_at, tz) <= last]
    per_day = totals_by_day(month_meals, tz)
    total = sum(per_day.values())
    days_logged = len(per_day)

    # วันนี้ยังไม่จบ จึงไม่นับเป็นวันเกิน/ขาด/พอดี
    burned = burned_by_day or {}
    finished = {d: c - burned.get(d, 0.0) for d, c in per_day.items() if d < today}
    counts = {"over": 0, "under": 0, "on_target": 0}
    if goal:
        for c in finished.values():
            counts[classify_day(c, goal)] += 1

    by_meal_kcal = {t: 0.0 for t in MEAL_TYPES}
    for m in month_meals:
        by_meal_kcal[m.meal_type if m.meal_type in by_meal_kcal else "snack"] += m.calories
    by_meal = {t: round(v / total, 4) if total else 0.0 for t, v in by_meal_kcal.items()}

    daily = []
    if end >= first:
        d = first
        while d <= end:
            daily.append({"date": d.isoformat(), "calories": round(per_day.get(d, 0.0), 2)})
            d += timedelta(days=1)

    return {
        "month": f"{year:04d}-{month:02d}",
        "goal": goal,
        "days_logged": days_logged,
        "total_calories": round(total, 2),
        "average_per_day": round(total / days_logged, 2) if days_logged else 0.0,
        "days_over": counts["over"],
        "days_under": counts["under"],
        "days_on_target": counts["on_target"],
        "most_frequent": _top_foods(month_meals, "times"),
        "most_calories": _top_foods(month_meals, "calories"),
        "by_meal": by_meal,
        "daily": daily,
    }


def months_range(month: str, span: int) -> tuple[date, date]:
    """ช่วงวันของกราฟน้ำหนัก: span เดือนย้อนหลังที่จบที่เดือน month (YYYY-MM)
    เช่น ("2026-12", 3) -> 1 ต.ค. 2026 ถึง 31 ธ.ค. 2026"""
    year, mon = int(month[:4]), int(month[5:])
    last_day = date(year, mon, calendar.monthrange(year, mon)[1])
    index = year * 12 + (mon - 1) - (span - 1)
    return date(index // 12, index % 12 + 1, 1), last_day


def weight_rate_per_week(weights: list[tuple[datetime, float]], today: date, tz: tzinfo,
                         since: datetime | None = None) -> float | None:
    """อัตราเปลี่ยนน้ำหนัก (กก./สัปดาห์) จากจุดแรกถึงจุดล่าสุดใน 4 สัปดาห์ (None = ข้อมูลไม่พอ)
    since = นับเฉพาะน้ำหนักหลังเวลานี้ (เช่น ตอนเปลี่ยนเป้าหมาย) โดยใช้น้ำหนักล่าสุดก่อนเวลานี้เป็นจุดเริ่ม"""
    window_start = today - timedelta(days=WEIGHT_WINDOW_DAYS)
    points = sorted((w for w in weights if local_day(w[0], tz) >= window_start), key=lambda w: w[0])
    if since is not None:
        before = [w for w in points if w[0] < since]
        points = before[-1:] + [w for w in points if w[0] >= since]
    if len(points) < 2:
        return None
    (t0, kg0), (t1, kg1) = points[0], points[-1]
    span_days = (t1 - t0).total_seconds() / 86400
    if span_days < MIN_WEIGHT_SPAN_DAYS:
        return None
    return (kg1 - kg0) / span_days * 7


def fat_free_mass(gender: str | None, weight_kg: float | None, height_cm: float | None) -> float | None:
    """ประมาณมวลไร้ไขมัน (กก.) สูตร Janmahasatian 2005
    ชาย: 9270 x W / (6680 + 216 x BMI), หญิง: 9270 x W / (8780 + 244 x BMI)"""
    if gender not in ("male", "female") or not weight_kg or not height_cm:
        return None
    bmi = weight_kg / (height_cm / 100) ** 2
    if gender == "male":
        return 9270 * weight_kg / (6680 + 216 * bmi)
    return 9270 * weight_kg / (8780 + 244 * bmi)


def min_net_calories(ffm: float, goal: float) -> float:
    """แคลสุทธิ (กิน - ออกกำลังกาย) ต่ำสุดที่ไม่เตือน = ค่าที่ต่ำกว่าระหว่าง
    - 30 x FFM (เกณฑ์ IOC) และ
    - เป้าของแอป - 10% (คนที่ลดน้ำหนักตามแผนของแอป ซึ่งมีเพดาน 1 กก./สัปดาห์และแคลขั้นต่ำคุมอยู่แล้ว ไม่โดนเตือน)"""
    return min(LOW_EA_KCAL_PER_KG_FFM * ffm, goal * (1 - ON_TARGET_BAND))


def low_energy_days(meals: list[Meal], burned_by_day: dict[date, float], days: list[date],
                    ffm: float | None, goal: float | None, tz: tzinfo) -> list[date]:
    """วันที่ออกกำลังกายแต่กินไม่พอ: แคลสุทธิต่ำกว่า min_net_calories
    นับเฉพาะวันที่ออกกำลังกาย และบันทึกอาหารอย่างน้อย 2 มื้อ (กันเตือนผิดจากบันทึกไม่ครบ)"""
    if not ffm or not goal:
        return []
    floor = min_net_calories(ffm, goal)
    eaten = totals_by_day(meals, tz)
    meal_count: dict[date, int] = defaultdict(int)
    for m in meals:
        meal_count[local_day(m.eaten_at, tz)] += 1
    return [d for d in days
            if burned_by_day.get(d, 0) > 0 and meal_count[d] >= MIN_MEALS_FOR_EA
            and eaten.get(d, 0.0) - burned_by_day[d] < floor]


def build_alerts(meals: list[Meal], weights: list[tuple[datetime, float]], goal: float | None,
                 bmr: float | None, gender: str | None, goal_type: str | None,
                 today: date, tz: tzinfo,
                 burned_by_day: dict[date, float] | None = None,
                 weight_kg: float | None = None, height_cm: float | None = None,
                 goal_set_at: datetime | None = None) -> dict:
    """การ์ดเตือน + แคลอรี่ 7 วันล่าสุด (6 วันก่อน + วันนี้)
    burned_by_day = แคลอรี่ที่เผาผลาญจากการออกกำลังกายแต่ละวัน (วันตามเวลาไทย)
    goal_set_at = เวลาที่เปลี่ยนเป้าหมายล่าสุด (None = ไม่ทราบ ใช้น้ำหนัก 4 สัปดาห์ทั้งหมด)
    last7: calories = สุทธิ (กิน - เผาผลาญ), eaten = กิน, burned = เผาผลาญ"""
    eaten = totals_by_day(meals, tz)
    burned = burned_by_day or {}
    days_with_data = set(eaten) | {d for d, b in burned.items() if b}
    per_day = {d: eaten.get(d, 0.0) - burned.get(d, 0.0) for d in days_with_data}  # สุทธิ

    def day_entry(d: date) -> dict:
        return {
            "date": d.isoformat(),
            "calories": round(per_day.get(d, 0.0), 2),
            "eaten": round(eaten.get(d, 0.0), 2),
            "burned": round(burned.get(d, 0.0), 2),
        }

    last7 = [day_entry(today - timedelta(days=i)) for i in range(6, -1, -1)]
    today_total = per_day.get(today, 0.0)

    # วันที่บันทึกอาหารใน 7 วันก่อนหน้า (ไม่รวมวันนี้ที่ยังไม่จบ)
    window = [today - timedelta(days=i) for i in range(7, 0, -1)]
    logged_days = [d for d in window if d in eaten]
    logged = [per_day[d] for d in logged_days]            # สุทธิ ใช้เทียบเป้า
    logged_eaten = [eaten[d] for d in logged_days]        # กินจริง ใช้เช็กกินน้อยเกินไป
    alerts: list[dict] = []

    if not goal:
        alerts.append(_alert("info", "need_profile", "กรอกข้อมูลร่างกายให้ครบ",
                             "ระบบจะคำนวณเป้าหมายแคลอรี่และเริ่มวิเคราะห์ให้"))
        return {"goal": goal, "alerts": alerts, "last7": last7}

    floor = max(bmr or 0, MIN_CALORIES.get(gender or "", 0))
    if len(logged) >= MIN_DAYS_FOR_ANALYSIS:
        avg = sum(logged) / len(logged)
        avg_eaten = sum(logged_eaten) / len(logged_eaten)
        over_days = sum(1 for c in logged if classify_day(c, goal) == "over")
        on_days = sum(1 for c in logged if classify_day(c, goal) == "on_target")
        if floor and avg_eaten < floor:
            alerts.append(_alert(
                "danger", "intake_too_low",
                f"7 วันที่ผ่านมากินเฉลี่ยเพียง {avg_eaten:,.0f} kcal/วัน",
                f"ต่ำกว่าระดับที่ปลอดภัย ({floor:,.0f} kcal) อาจทำให้ระบบเผาผลาญลดลงและขาดสารอาหาร "
                "ถ้าบันทึกไม่ครบทุกมื้อ ตัวเลขนี้อาจต่ำกว่าความจริง",
            ))
        elif avg > goal * (1 + ON_TARGET_BAND) and over_days >= MIN_DAYS_FOR_ANALYSIS:
            excess = avg - goal
            kg_week = excess * 7 / KCAL_PER_KG
            alerts.append(_alert(
                "warning", "intake_over_goal",
                f"7 วันที่ผ่านมา กินเกินเป้า {over_days} วัน",
                f"เฉลี่ยเกินวันละ {excess:,.0f} kcal ถ้ากินแบบนี้ต่อ น้ำหนักอาจขึ้นประมาณ "
                f"{kg_week:.1f} กก./สัปดาห์",
            ))
        elif on_days >= 5:
            alerts.append(_alert("good", "on_track", f"กินตามเป้า {on_days} จาก {len(logged)} วัน",
                                 "ทำต่อแบบนี้ได้เลย"))
    # บันทึกไม่ถึง 3 วัน: ยังไม่วิเคราะห์ย้อนหลัง และไม่แสดงการ์ดแนะนำ

    if today_total > goal:
        hint = "มื้อถัดไปเลือกเมนูเบาๆ หรือข้ามของว่าง"
        if burned.get(today):
            hint = f"หักการออกกำลังกาย {burned[today]:,.0f} kcal แล้ว " + hint
        alerts.append(_alert("warning", "today_over_goal",
                             f"วันนี้กินเกินเป้าแล้ว {today_total - goal:,.0f} kcal", hint))

    ffm = fat_free_mass(gender, weight_kg, height_cm)
    today_burned = burned.get(today, 0.0)
    # วันนี้ A: ออกกำลังกายตั้งแต่ 500 kcal แล้วกินยังไม่พอ ⇒ ต้องกินอีกเท่าไร
    short = 0.0
    if ffm and today_burned >= TODAY_EA_MIN_BURNED:
        short = min_net_calories(ffm, goal) - (eaten.get(today, 0.0) - today_burned)
    # วันนี้ C: เผาผลาญจากการออกกำลังกายมากกว่าเป้าแคลทั้งวัน (มักเป็นบันทึกผิด หรือหนักเกินไปจริง)
    # เป็นเรื่องเดียวกับ A จึงรวมเป็นการ์ดเดียว (ใส่ "ต้องกินอีก" ไว้ในการ์ดนี้ ไม่ขึ้นการ์ด A ซ้ำ)
    if today_burned > goal:
        eat_more = f"ต้องกินอีกอย่างน้อย {short:,.0f} kcal ให้ร่างกายมีพลังงานพอ · " if short > 0 else ""
        alerts.append(_alert(
            "danger", "today_exercise_extreme",
            f"วันนี้ออกกำลังกายเผาผลาญ {today_burned:,.0f} kcal มากกว่าพลังงานที่ควรได้ทั้งวัน ({goal:,.0f} kcal)",
            f"{eat_more}ตรวจว่าบันทึกเวลาถูกไหม · "
            "ถ้าเวียนหัว เจ็บหน้าอก หรือหายใจไม่ทัน ให้หยุดและพบแพทย์",
        ))
    elif short > 0:
        alerts.append(_alert(
            "warning", "today_low_energy",
            f"วันนี้ออกกำลังกายเผาผลาญ {today_burned:,.0f} kcal ต้องกินอีกอย่างน้อย {short:,.0f} kcal",
            "ให้ร่างกายมีพลังงานพอซ่อมแซมกล้ามเนื้อและทำงานปกติ กินแล้วการแจ้งเตือนนี้จะหายไปเอง",
        ))

    low_ea = low_energy_days(meals, burned, window, ffm, goal, tz)
    if len(low_ea) >= LOW_EA_ALERT_DAYS:
        alerts.append(_alert(
            "danger", "low_energy_availability",
            f"ออกกำลังกายหนักแต่กินไม่พอ {len(low_ea)} วัน ใน 7 วันที่ผ่านมา",
            "หักพลังงานที่ใช้ออกกำลังกายแล้ว ร่างกายเหลือพลังงานไม่พอใช้ เสี่ยงอ่อนเพลียและบาดเจ็บ "
            "วันที่ออกกำลังกายให้กินเพิ่มจนถึงเป้า ถ้าบันทึกไม่ครบทุกมื้อ ตัวเลขนี้อาจต่ำกว่าความจริง",
        ))

    # ลดเร็วเกิน = เรื่องความปลอดภัย เตือนเสมอไม่ว่าเป้าหมายไหน (ดูทั้ง 4 สัปดาห์ และช่วงหลังเปลี่ยนเป้า)
    # เทียบกับเป้าหมาย (ขึ้นสวนทาง / ลดได้ปลอดภัย) = นับเฉพาะน้ำหนักหลังเปลี่ยนเป้าหมาย
    # เช่น เพิ่มน้ำหนักจนถึงเป้าแล้วเปลี่ยนเป็นรักษาน้ำหนัก น้ำหนักที่ขึ้นช่วงก่อนไม่ถือว่าสวนทาง
    rate = weight_rate_per_week(weights, today, tz)
    goal_rate = rate if goal_set_at is None else weight_rate_per_week(weights, today, tz, since=goal_set_at)
    rates = [r for r in (rate, goal_rate) if r is not None]
    fastest_loss = min(rates) if rates else None
    if fastest_loss is not None and fastest_loss < -DANGER_LOSS_KG_PER_WEEK:
        alerts.append(_alert("danger", "weight_loss_too_fast",
                             f"น้ำหนักลดเร็วเกินไป {abs(fastest_loss):.1f} กก./สัปดาห์",
                             "ลดเกิน 1.4 กก./สัปดาห์ เสี่ยงนิ่วในถุงน้ำดีและเสียกล้ามเนื้อ "
                             "กินให้ถึงเป้าแคลอรี่ ถ้ายังลดเร็วแบบนี้ควรปรึกษาแพทย์"))
    elif fastest_loss is not None and fastest_loss < -MAX_SAFE_LOSS_KG_PER_WEEK:
        alerts.append(_alert("warning", "weight_loss_fast",
                             f"น้ำหนักลดเร็วกว่าที่แนะนำ {abs(fastest_loss):.1f} กก./สัปดาห์",
                             "ไม่ควรลดเกิน 1 กก./สัปดาห์ ลองเพิ่มพลังงานจากอาหารให้ใกล้เป้า"))
    elif goal_rate is not None:
        if goal_rate > FAST_GAIN_KG_PER_WEEK and goal_type in ("lose", "maintain"):
            alerts.append(_alert("warning", "weight_gain_fast",
                                 f"น้ำหนักขึ้น {goal_rate:.1f} กก./สัปดาห์",
                                 "สวนทางกับเป้าหมาย ลองดูว่ามื้อไหนกินเกินบ่อย"))
        elif goal_type == "lose" and -MAX_SAFE_LOSS_KG_PER_WEEK <= goal_rate < 0:
            alerts.append(_alert("good", "weight_loss_safe",
                                 f"น้ำหนักลดลง {abs(goal_rate):.1f} กก./สัปดาห์",
                                 "อยู่ในเกณฑ์ปลอดภัย (ไม่เกิน 1 กก./สัปดาห์)"))

    alerts.sort(key=lambda a: ALERT_ORDER[a["level"]])
    return {"goal": goal, "alerts": alerts, "last7": last7}


ALERT_ORDER = {"danger": 0, "warning": 1, "info": 2, "good": 3}
REACHED_MARGIN_KG = 0.5        # ห่างจากเป้าไม่เกิน 0.5 กก. ถือว่าถึงเป้า
FAST_AHEAD_OF_PLAN_KG = 1.5    # เร็วกว่าแผนตั้งแต่ 1.5 กก. ถือว่าเร็วเกินไป


def target_alerts(goal_type: str | None, weight: float | None, target_weight: float | None,
                  progress: dict | None) -> list[dict]:
    """การ์ดเตือนเกี่ยวกับน้ำหนักเป้าหมาย: ถึงเป้าแล้ว / เลยเป้า / เร็วกว่าแผนมาก"""
    if goal_type not in ("lose", "gain") or weight is None or target_weight is None:
        return []
    losing = goal_type == "lose"
    past = (target_weight - weight) if losing else (weight - target_weight)   # เลยเป้ามากี่กิโล
    if past > REACHED_MARGIN_KG:
        word = "ต่ำกว่า" if losing else "เกิน"
        return [_alert("warning", "past_target",
                       f"น้ำหนัก{word}เป้าแล้ว {past:.1f} กก.",
                       f"ไม่ต้อง{'ลด' if losing else 'เพิ่ม'}ต่อแล้ว ควรเปลี่ยนเป็นรักษาน้ำหนัก "
                       "กดปุ่มที่การ์ดน้ำหนักด้านล่าง")]
    if past >= -REACHED_MARGIN_KG:
        return [_alert("good", "target_reached", "ถึงน้ำหนักเป้าหมายแล้ว 🎉",
                       "ตอนนี้แคลต่อวันปรับเป็นแบบรักษาน้ำหนักแล้ว เลือกรักษาน้ำหนักหรือตั้งเป้าใหม่ที่การ์ดน้ำหนัก")]
    if progress and progress.get("behind_kg") is not None and progress["behind_kg"] <= -FAST_AHEAD_OF_PLAN_KG:
        ahead = -progress["behind_kg"]
        word = "ลด" if losing else "เพิ่ม"
        return [_alert("danger", "ahead_of_plan",
                       f"{word}น้ำหนักเร็วกว่าแผน {ahead:.1f} กก.",
                       f"{word}เร็วเกินไปอาจเสียกล้ามเนื้อและขาดสารอาหาร "
                       "กินให้ถึงเป้าแคลอรี่ทุกวัน ไม่ต้องกินน้อยกว่าที่แอปแนะนำ")]
    return []


def _alert(level: str, code: str, title: str, detail: str) -> dict:
    return {"level": level, "code": code, "title": title, "detail": detail}
