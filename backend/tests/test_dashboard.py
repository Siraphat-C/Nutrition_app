from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

from dashboard import (
    Meal,
    build_alerts,
    classify_day,
    month_summary,
    totals_by_day,
    weight_rate_per_week,
)

TZ = ZoneInfo("Asia/Bangkok")
TODAY = date(2026, 11, 19)


def at(d: date, hour: int = 12) -> datetime:
    return datetime(d.year, d.month, d.day, hour, tzinfo=TZ)


def meal(d: date, kcal: float, name: str = "khao_man_kai", meal_type: str = "lunch", hour: int = 12) -> Meal:
    return Meal(eaten_at=at(d, hour), meal_type=meal_type, food_name=name, calories=kcal)


def codes(result: dict) -> list[str]:
    return [a["code"] for a in result["alerts"]]


def test_totals_use_bangkok_day():
    # 23:30 UTC ของวันที่ 18 = 06:30 วันที่ 19 เวลาไทย
    utc_late = datetime(2026, 11, 18, 23, 30, tzinfo=ZoneInfo("UTC"))
    totals = totals_by_day([Meal(utc_late, "breakfast", "x", 400)], TZ)
    assert totals == {TODAY: 400}


def test_classify_day_band():
    assert classify_day(1650, 1650) == "on_target"
    assert classify_day(1810, 1650) == "on_target"   # +9.7%
    assert classify_day(1830, 1650) == "over"
    assert classify_day(1480, 1650) == "under"


def test_month_summary_counts_and_rankings():
    meals = [
        meal(date(2026, 11, 1), 2000, "khao_man_kai"),
        meal(date(2026, 11, 2), 1650, "khao_moo_daeng"),
        meal(date(2026, 11, 3), 900, "khao_man_kai", "breakfast"),
        meal(date(2026, 11, 19), 500, "khao_kha_moo", "dinner"),  # วันนี้ ไม่นับเกิน/ขาด
        meal(date(2026, 10, 31), 3000, "khao_pad_moo"),           # คนละเดือน
    ]
    s = month_summary(meals, 1650, 2026, 11, TODAY, TZ)
    assert s["days_logged"] == 4
    assert s["total_calories"] == 5050
    assert (s["days_over"], s["days_on_target"], s["days_under"]) == (1, 1, 1)
    assert s["most_frequent"][0] == {"food_name": "khao_man_kai", "food_name_th": "khao_man_kai",
                                     "times": 2, "calories": 2900}   # ไม่มีชื่อไทย = ใช้ชื่อคลาส
    assert s["most_calories"][0]["food_name"] == "khao_man_kai"
    assert len(s["daily"]) == 19                       # 1-19 พ.ย. (ยังไม่ถึงวันที่ 20)
    assert abs(sum(s["by_meal"].values()) - 1) < 0.001


def test_month_summary_empty_month():
    s = month_summary([], 1650, 2026, 12, TODAY, TZ)
    assert s["days_logged"] == 0
    assert s["average_per_day"] == 0
    assert s["daily"] == []                           # เดือนในอนาคต


def test_alert_over_goal_with_projection():
    meals = [meal(TODAY - timedelta(days=i), 2000) for i in range(1, 8)]
    r = build_alerts(meals, [], 1650, 1600, "male", "lose", TODAY, TZ)
    assert codes(r) == ["intake_over_goal"]
    assert "0.3 กก./สัปดาห์" in r["alerts"][0]["detail"]   # 350*7/7700 = 0.32
    assert len(r["last7"]) == 7 and r["last7"][-1]["date"] == TODAY.isoformat()


def test_alert_intake_too_low_is_danger():
    meals = [meal(TODAY - timedelta(days=i), 900) for i in range(1, 5)]
    r = build_alerts(meals, [], 1650, 1400, "female", "lose", TODAY, TZ)
    assert r["alerts"][0]["level"] == "danger"
    assert r["alerts"][0]["code"] == "intake_too_low"


def test_alert_needs_three_days():
    meals = [meal(TODAY - timedelta(days=1), 900)]
    r = build_alerts(meals, [], 1650, 1400, "female", "lose", TODAY, TZ)
    assert codes(r) == []   # ยังไม่ถึง 3 วัน ไม่เตือนอะไร


def test_alert_today_over_goal():
    r = build_alerts([meal(TODAY, 1900)], [], 1650, 1400, "female", "maintain", TODAY, TZ)
    assert "today_over_goal" in codes(r)


def test_weight_loss_too_fast_and_ordering():
    weights = [(at(TODAY - timedelta(days=14)), 70.0), (at(TODAY), 67.0)]  # -1.5 กก./สัปดาห์
    meals = [meal(TODAY - timedelta(days=i), 1650) for i in range(1, 8)]
    r = build_alerts(meals, weights, 1650, 1500, "male", "lose", TODAY, TZ)
    assert r["alerts"][0]["code"] == "weight_loss_too_fast"
    assert r["alerts"][-1]["level"] == "good"


def test_weight_gain_fast_only_when_not_gaining():
    weights = [(at(TODAY - timedelta(days=7)), 60.0), (at(TODAY), 61.0)]
    assert "weight_gain_fast" in codes(build_alerts([], weights, 1650, 1400, "female", "maintain", TODAY, TZ))
    assert "weight_gain_fast" not in codes(build_alerts([], weights, 1650, 1400, "female", "gain", TODAY, TZ))


def test_weight_rate_needs_span():
    close = [(at(TODAY - timedelta(days=2)), 60.0), (at(TODAY), 59.0)]
    assert weight_rate_per_week(close, TODAY, TZ) is None
    old = [(at(TODAY - timedelta(days=60)), 70.0), (at(TODAY), 60.0)]
    assert weight_rate_per_week(old, TODAY, TZ) is None   # จุดเก่าเกิน 4 สัปดาห์


def test_no_goal_asks_for_profile():
    assert codes(build_alerts([], [], None, None, None, None, TODAY, TZ)) == ["need_profile"]


def test_exercise_is_subtracted_from_goal_comparison():
    # กิน 2,100 ต่อวัน (เกินเป้า 1,650 เกิน 10%) แต่ออกกำลังกายวันละ 400 -> สุทธิ 1,700 = พอดี
    days = [TODAY - timedelta(days=i) for i in range(1, 8)]
    meals = [meal(d, 2100) for d in days]
    burned = {d: 400 for d in days}
    with_ex = build_alerts(meals, [], 1650, 1400, "female", "lose", TODAY, TZ, burned)
    without = build_alerts(meals, [], 1650, 1400, "female", "lose", TODAY, TZ)
    assert "intake_over_goal" in codes(without)
    assert "intake_over_goal" not in codes(with_ex)
    assert "on_track" in codes(with_ex)
    day = with_ex["last7"][-2]
    assert (day["eaten"], day["burned"], day["calories"]) == (2100, 400, 1700)


def test_intake_too_low_uses_food_eaten_not_net():
    # กินวันละ 1,300 (สูงกว่าขั้นต่ำ 1,200) ออกกำลังกาย 500 -> สุทธิ 800 แต่ไม่ถือว่ากินน้อยเกินไป
    days = [TODAY - timedelta(days=i) for i in range(1, 8)]
    meals = [meal(d, 1300) for d in days]
    burned = {d: 500 for d in days}
    result = build_alerts(meals, [], 1650, 1100, "female", "lose", TODAY, TZ, burned)
    assert "intake_too_low" not in codes(result)


def test_today_over_goal_after_exercise():
    meals = [meal(TODAY, 2000)]
    assert "today_over_goal" in codes(build_alerts(meals, [], 1650, 1400, "male", "lose", TODAY, TZ))
    result = build_alerts(meals, [], 1650, 1400, "male", "lose", TODAY, TZ, {TODAY: 500})
    assert "today_over_goal" not in codes(result)
    assert result["last7"][-1]["calories"] == 1500


def test_month_summary_counts_net_of_exercise():
    from datetime import date, datetime, timezone
    from dashboard import Meal, month_summary
    day = datetime(2026, 11, 10, 5, tzinfo=timezone.utc)
    meals = [Meal(day, "lunch", "khao_man_kai", 2500)]
    plain = month_summary(meals, 2000, 2026, 11, date(2026, 11, 26), timezone.utc)
    net = month_summary(meals, 2000, 2026, 11, date(2026, 11, 26), timezone.utc, {day.date(): 500})
    assert plain["days_over"] == 1
    assert net["days_over"] == 0 and net["days_on_target"] == 1   # 2,500 - 500 = 2,000


def test_target_alerts():
    from dashboard import target_alerts
    assert target_alerts("maintain", 70, 65, None) == []
    assert target_alerts("lose", 70, None, None) == []
    below = target_alerts("lose", 63, 65, None)
    assert below[0]["code"] == "past_target" and "2.0" in below[0]["title"]
    assert target_alerts("lose", 65.3, 65, None)[0]["code"] == "target_reached"
    fast = target_alerts("lose", 72, 65, {"behind_kg": -2.0})
    assert fast[0]["code"] == "ahead_of_plan" and fast[0]["level"] == "danger"
    assert target_alerts("lose", 72, 65, {"behind_kg": -1.0}) == []      # เร็วกว่าแผนนิดหน่อย ไม่เตือน
    assert target_alerts("gain", 67, 65, None)[0]["code"] == "past_target"


def test_weight_loss_fast_levels():
    # -1.2 กก./สัปดาห์: เกินที่แนะนำ (1 กก.) แต่ยังไม่ถึงระดับอันตราย (1.4 กก.)
    w = [(at(TODAY - timedelta(days=14)), 70.0), (at(TODAY), 67.6)]
    c = codes(build_alerts([], w, 1650, 1500, "male", "lose", TODAY, TZ))
    assert "weight_loss_fast" in c and "weight_loss_too_fast" not in c
    # -1.0 กก./สัปดาห์ พอดีเกณฑ์ = ปลอดภัย
    w = [(at(TODAY - timedelta(days=14)), 70.0), (at(TODAY), 68.0)]
    c = codes(build_alerts([], w, 1650, 1500, "male", "lose", TODAY, TZ))
    assert "weight_loss_safe" in c


def test_fat_free_mass_janmahasatian():
    from dashboard import fat_free_mass
    # ชาย 70 กก. 175 ซม. (BMI 22.86): 648,900 / (6680 + 4,937) ≈ 55.9 กก.
    assert abs(fat_free_mass("male", 70, 175) - 55.86) < 0.05
    # หญิง 60 กก. 160 ซม. (BMI 23.44): 556,200 / (8780 + 5,719) ≈ 38.4 กก.
    assert abs(fat_free_mass("female", 60, 160) - 38.36) < 0.05
    assert fat_free_mass(None, 70, 175) is None


def two_meals(d: date, kcal_each: float) -> list[Meal]:
    return [meal(d, kcal_each, meal_type="breakfast", hour=8), meal(d, kcal_each, meal_type="dinner", hour=19)]


def test_low_energy_availability_alert():
    # ชาย 70 กก. 175 ซม. FFM ≈ 56 กก. ⇒ EA < 30 เมื่อ (กิน - เผา) < ~1,680 kcal
    d1, d2 = TODAY - timedelta(days=1), TODAY - timedelta(days=2)
    meals = two_meals(d1, 900) + two_meals(d2, 900)          # กินวันละ 1,800
    burned = {d1: 600.0, d2: 600.0}                            # เหลือ 1,200 ⇒ EA ≈ 21
    r = build_alerts(meals, [], 2500, 1650, "male", "maintain", TODAY, TZ, burned,
                     weight_kg=70, height_cm=175)
    assert "low_energy_availability" in codes(r)
    # วันเดียวยังไม่เตือน
    r = build_alerts(meals, [], 2500, 1650, "male", "maintain", TODAY, TZ, {d1: 600.0},
                     weight_kg=70, height_cm=175)
    assert "low_energy_availability" not in codes(r)


def test_low_energy_ignores_incomplete_logs_and_today():
    d1, d2 = TODAY - timedelta(days=1), TODAY - timedelta(days=2)
    # บันทึกอาหารแค่มื้อเดียว = อาจบันทึกไม่ครบ ไม่นับ
    meals = [meal(d1, 900), meal(d2, 900)]
    r = build_alerts(meals, [], 2500, 1650, "male", "maintain", TODAY, TZ, {d1: 600.0, d2: 600.0},
                     weight_kg=70, height_cm=175)
    assert "low_energy_availability" not in codes(r)
    # วันนี้ยังไม่จบวัน ไม่นับ
    meals = two_meals(TODAY, 300) + two_meals(d1, 300)
    r = build_alerts(meals, [], 2500, 1650, "male", "maintain", TODAY, TZ, {TODAY: 1500.0, d1: 1500.0},
                     weight_kg=70, height_cm=175)
    assert "low_energy_availability" not in codes(r)
    # ไม่มีส่วนสูง/เพศ = คำนวณ FFM ไม่ได้ ไม่เตือน
    meals = two_meals(d1, 300) + two_meals(d2, 300)
    r = build_alerts(meals, [], 2500, 1650, None, "maintain", TODAY, TZ, {d1: 1500.0, d2: 1500.0})
    assert "low_energy_availability" not in codes(r)


def test_low_energy_skips_people_eating_to_their_diet_plan():
    # เป้าลดน้ำหนักของแอป 1,500 kcal: เกณฑ์ = min(30 x 55.9 ≈ 1,676, 1,500 - 10% = 1,350) = 1,350
    d1, d2 = TODAY - timedelta(days=1), TODAY - timedelta(days=2)
    meals = two_meals(d1, 900) + two_meals(d2, 900)          # กิน 1,800 เผา 400 = สุทธิ 1,400 (ตามแผน)
    r = build_alerts(meals, [], 1500, 1650, "male", "lose", TODAY, TZ, {d1: 400.0, d2: 400.0},
                     weight_kg=70, height_cm=175)
    assert "low_energy_availability" not in codes(r)
    # ไม่กินคืนเลย: กิน 1,800 เผา 900 = สุทธิ 900 ต่ำกว่าแผนมาก ⇒ เตือน
    r = build_alerts(meals, [], 1500, 1650, "male", "lose", TODAY, TZ, {d1: 900.0, d2: 900.0},
                     weight_kg=70, height_cm=175)
    assert "low_energy_availability" in codes(r)


def test_today_exercise_extreme_merges_eat_more_into_one_card():
    # เผา 7,313 kcal วันนี้ ยังไม่ได้กิน, เป้า 2,535 ⇒ การ์ดแดงใบเดียว (ไม่ขึ้นการ์ดส้มซ้ำ)
    r = build_alerts([], [], 2535, 1800, "male", "maintain", TODAY, TZ, {TODAY: 7313.0},
                     weight_kg=70, height_cm=175)
    c = codes(r)
    assert "today_exercise_extreme" in c and "today_low_energy" not in c
    extreme = next(a for a in r["alerts"] if a["code"] == "today_exercise_extreme")
    # ต้องกินอีก = เกณฑ์ (min(1,676, 2,281.5) = 1,676) - (0 - 7,313) ≈ 8,989 ย้ายมาอยู่ในการ์ดแดง
    assert "8,989" in extreme["detail"]
    # กินพอแล้ว ⇒ การ์ดแดงยังเตือนเรื่องหนักเกิน แต่ไม่มีข้อความให้กินเพิ่ม
    r = build_alerts(two_meals(TODAY, 4500), [], 2535, 1800, "male", "maintain", TODAY, TZ, {TODAY: 7313.0},
                     weight_kg=70, height_cm=175)
    extreme = next(a for a in r["alerts"] if a["code"] == "today_exercise_extreme")
    assert "ต้องกินอีก" not in extreme["detail"]


def test_today_low_energy_threshold_and_clears_after_eating():
    # เผาแค่ 300 kcal (ไม่ถึง 500) ⇒ ไม่เตือน
    r = build_alerts([], [], 2535, 1800, "male", "maintain", TODAY, TZ, {TODAY: 300.0},
                     weight_kg=70, height_cm=175)
    assert "today_low_energy" not in codes(r)
    # เผา 600 ยังไม่กิน ⇒ เตือน, กินแล้ว 2,400 (สุทธิ 1,800 ≥ 1,676) ⇒ หาย
    r = build_alerts([], [], 2535, 1800, "male", "maintain", TODAY, TZ, {TODAY: 600.0},
                     weight_kg=70, height_cm=175)
    assert "today_low_energy" in codes(r)
    r = build_alerts(two_meals(TODAY, 1200), [], 2535, 1800, "male", "maintain", TODAY, TZ, {TODAY: 600.0},
                     weight_kg=70, height_cm=175)
    assert "today_low_energy" not in codes(r)


def test_weight_gain_before_goal_change_is_not_against_new_goal():
    # เพิ่มน้ำหนักจนถึงเป้า (60 -> 64 ใน 7 วัน) แล้วเปลี่ยนเป็นรักษาน้ำหนัก
    changed = at(TODAY - timedelta(days=7), 18)
    weights = [(at(TODAY - timedelta(days=14)), 60.0), (at(TODAY - timedelta(days=7)), 64.0),
               (at(TODAY), 64.2)]
    assert "weight_gain_fast" in codes(build_alerts([], weights, 1650, 1400, "female", "maintain", TODAY, TZ))
    r = build_alerts([], weights, 1650, 1400, "female", "maintain", TODAY, TZ, goal_set_at=changed)
    assert "weight_gain_fast" not in codes(r)
    # หลังเปลี่ยนเป้ายังขึ้นเร็วอยู่ = เตือนตามปกติ
    weights[-1] = (at(TODAY), 65.5)
    r = build_alerts([], weights, 1650, 1400, "female", "maintain", TODAY, TZ, goal_set_at=changed)
    assert "weight_gain_fast" in codes(r)


def test_weight_rate_since_goal_change_needs_span():
    changed = at(TODAY - timedelta(days=2), 18)
    weights = [(at(TODAY - timedelta(days=14)), 60.0), (at(TODAY - timedelta(days=3)), 64.0),
               (at(TODAY), 64.5)]
    assert weight_rate_per_week(weights, TODAY, TZ, since=changed) is None   # ห่างกันแค่ 3 วัน
    r = build_alerts([], weights, 1650, 1400, "female", "maintain", TODAY, TZ, goal_set_at=changed)
    assert "weight_gain_fast" not in codes(r)


def test_fast_loss_still_warned_after_goal_change():
    # ลดเร็วช่วงก่อนเปลี่ยนเป้า ก็ยังต้องเตือน (เรื่องความปลอดภัย)
    changed = at(TODAY - timedelta(days=1), 18)
    weights = [(at(TODAY - timedelta(days=14)), 70.0), (at(TODAY - timedelta(days=1)), 66.0),
               (at(TODAY), 66.0)]
    r = build_alerts([], weights, 1650, 1500, "male", "maintain", TODAY, TZ, goal_set_at=changed)
    assert "weight_loss_too_fast" in codes(r)


def test_months_range():
    from dashboard import months_range
    assert months_range("2026-12", 1) == (date(2026, 12, 1), date(2026, 12, 31))
    assert months_range("2026-12", 3) == (date(2026, 10, 1), date(2026, 12, 31))
    assert months_range("2026-02", 6) == (date(2025, 9, 1), date(2026, 2, 28))
    assert months_range("2028-02", 1) == (date(2028, 2, 1), date(2028, 2, 29))
