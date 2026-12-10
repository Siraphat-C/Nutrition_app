"""สถิติการสแกน: ทุกครั้งที่ผู้ใช้สแกนรูป จดผลไว้ 1 แถวในตาราง scan_events (migration 011)
แล้วสรุปให้แอดมินดูว่าแต่ละผลเกิดบ่อยแค่ไหน (ไม่ใช่อาหาร, AI ไม่แน่ใจ, รูปไม่ชัด, เมนูไหนสับสนกับเมนูไหน)

ไม่เก็บรูป เก็บแค่ผลการทาย ใช้ดูว่าโมเดลเจอรูปแบบไหนในการใช้งานจริง และควรเก็บรูปเพิ่มให้เมนูไหน
"""
from collections import Counter, defaultdict
from datetime import date, datetime, timedelta, tzinfo

# ผลการสแกน (ตรงกับ status ที่ /api/analyze ตอบ)
STATUSES = ("ok", "uncertain", "bad_image", "not_food")
NOT_FOOD_REASONS = ("no_food", "person")
MAX_DAYS = 365
TOP_PAIRS = 10


def _num(value) -> float | None:
    return None if value is None else round(float(value), 4)


def event_row(user_id: int, status: str, reason: str | None = None, candidates: list[dict] | None = None,
              food_prob: float | None = None, issues: list[str] | None = None) -> dict:
    """แถวที่จะบันทึกลง scan_events จากผลของ /api/analyze"""
    if status not in STATUSES:
        raise ValueError(f"status ไม่ถูกต้อง: {status}")
    c = list(candidates or [])
    top1 = c[0] if len(c) > 0 else {}
    top2 = c[1] if len(c) > 1 else {}
    return {
        "user_id": user_id,
        "status": status,
        "reason": reason if status == "not_food" else None,
        "top1_food": top1.get("food_name"),
        "top1_conf": _num(top1.get("confidence")),
        "top2_food": top2.get("food_name"),
        "top2_conf": _num(top2.get("confidence")),
        "food_prob": _num(food_prob),
        "issues": list(issues or []),
    }


def _parse_time(value) -> datetime:
    if isinstance(value, datetime):
        return value
    return datetime.fromisoformat(str(value).replace("Z", "+00:00"))


def summarize(rows: list[dict], today: date, days: int, tz: tzinfo, names_th: dict[str, str] | None = None) -> dict:
    """สรุปสถิติจากแถว scan_events ช่วง `days` วันล่าสุด (นับ today เป็นวันสุดท้าย)"""
    names_th = names_th or {}
    first_day = today - timedelta(days=days - 1)
    rows = [r for r in rows if first_day <= _parse_time(r["scanned_at"]).astimezone(tz).date() <= today]

    by_status = Counter({s: 0 for s in STATUSES})
    by_reason = Counter({r: 0 for r in NOT_FOOD_REASONS})
    menus: dict[str, dict] = defaultdict(lambda: {"scans": 0, "uncertain": 0, "saved": 0, "conf_sum": 0.0})
    pairs: Counter = Counter()
    daily = {first_day + timedelta(days=i): Counter() for i in range(days)}
    saved = 0

    for r in rows:
        st = r["status"]
        by_status[st] += 1
        is_saved = r.get("saved_menu_id") is not None
        saved += is_saved
        day = _parse_time(r["scanned_at"]).astimezone(tz).date()
        daily[day]["total"] += 1
        daily[day][st] += 1
        if st == "not_food":
            by_reason[r.get("reason") or "no_food"] += 1
            continue
        top1 = r.get("top1_food")
        if top1:
            m = menus[top1]
            m["scans"] += 1
            m["uncertain"] += st != "ok"
            m["saved"] += is_saved
            m["conf_sum"] += float(r.get("top1_conf") or 0)
        top2 = r.get("top2_food")
        if st != "ok" and top1 and top2:
            pairs[tuple(sorted((top1, top2)))] += 1   # คู่ไม่สนลำดับ: หมูแดง/หน้าเป็ด = หน้าเป็ด/หมูแดง

    total = len(rows)
    food_scans = total - by_status["not_food"]
    return {
        "days": days,
        "first_day": first_day.isoformat(),
        "last_day": today.isoformat(),
        "total": total,
        "by_status": dict(by_status),
        "not_food_by_reason": dict(by_reason),
        "saved": saved,
        # อัตราที่ผู้ใช้กดบันทึก คิดจากสแกนที่เป็นอาหาร (สแกนที่ไม่ใช่อาหารบันทึกไม่ได้อยู่แล้ว)
        "save_rate": round(saved / food_scans, 4) if food_scans else None,
        "menus": sorted(
            (
                {
                    "food_name": name,
                    "food_name_th": names_th.get(name),
                    "scans": m["scans"],
                    "uncertain": m["uncertain"],
                    "saved": m["saved"],
                    "avg_confidence": round(m["conf_sum"] / m["scans"], 4),
                }
                for name, m in menus.items()
            ),
            key=lambda m: (-m["scans"], m["food_name"]),
        ),
        "confused_pairs": [
            {"a": a, "b": b, "a_th": names_th.get(a), "b_th": names_th.get(b), "count": n}
            for (a, b), n in sorted(pairs.items(), key=lambda kv: (-kv[1], kv[0]))[:TOP_PAIRS]
        ],
        "daily": [
            {"date": d.isoformat(), "total": c["total"], "not_food": c["not_food"],
             "uncertain": c["uncertain"] + c["bad_image"]}
            for d, c in sorted(daily.items())
        ],
    }
