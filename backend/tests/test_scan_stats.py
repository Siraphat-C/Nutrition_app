from datetime import date, datetime, timezone
from zoneinfo import ZoneInfo

import pytest

from scan_stats import event_row, summarize

TZ = ZoneInfo("Asia/Bangkok")
TODAY = date(2026, 12, 9)


def cand(name, conf):
    return {"food_name": name, "confidence": conf}


def row(status, top1=None, c1=None, top2=None, c2=None, reason=None, saved=None, at="2026-12-09T03:00:00Z"):
    return {"status": status, "reason": reason, "top1_food": top1, "top1_conf": c1,
            "top2_food": top2, "top2_conf": c2, "saved_menu_id": saved, "scanned_at": at}


def test_event_row_keeps_top_two():
    r = event_row(7, "uncertain", candidates=[cand("a", 0.312345), cand("b", 0.28), cand("c", 0.1)], food_prob=0.97)
    assert r["top1_food"] == "a" and r["top1_conf"] == 0.3123
    assert r["top2_food"] == "b" and r["food_prob"] == 0.97 and r["reason"] is None


def test_event_row_not_food_has_no_menu():
    r = event_row(7, "not_food", reason="person", food_prob=0.2)
    assert r["reason"] == "person" and r["top1_food"] is None and r["top2_food"] is None


def test_event_row_rejects_unknown_status():
    with pytest.raises(ValueError):
        event_row(7, "weird")


def test_summarize_counts_and_save_rate():
    rows = [
        row("ok", "moo", 0.9, "ped", 0.05, saved=1),
        row("uncertain", "moo", 0.4, "ped", 0.3),
        row("uncertain", "ped", 0.35, "moo", 0.3, saved=2),
        row("not_food", reason="person"),
        row("not_food", reason="no_food"),
    ]
    s = summarize(rows, TODAY, 7, TZ, {"moo": "หมูแดง"})
    assert s["total"] == 5
    assert s["by_status"] == {"ok": 1, "uncertain": 2, "bad_image": 0, "not_food": 2}
    assert s["not_food_by_reason"] == {"no_food": 1, "person": 1}
    assert s["saved"] == 2 and s["save_rate"] == round(2 / 3, 4)
    moo = s["menus"][0]
    assert moo["food_name"] == "moo" and moo["food_name_th"] == "หมูแดง"
    assert moo["scans"] == 2 and moo["uncertain"] == 1 and moo["avg_confidence"] == 0.65
    # คู่เดียวกันไม่สนลำดับ และนับเฉพาะสแกนที่ไม่แน่ใจ
    assert s["confused_pairs"] == [{"a": "moo", "b": "ped", "a_th": "หมูแดง", "b_th": None, "count": 2}]


def test_summarize_uses_local_day_and_window():
    rows = [
        row("ok", "moo", 0.9, at="2026-12-08T18:30:00Z"),   # 01:30 วันที่ 9 เวลาไทย
        row("ok", "moo", 0.9, at="2026-12-02T16:59:00Z"),   # 23:59 วันที่ 2 = นอกช่วง 7 วัน (3-9)
        row("not_food", at=datetime(2026, 12, 3, 1, 0, tzinfo=timezone.utc)),
    ]
    s = summarize(rows, TODAY, 7, TZ)
    assert s["total"] == 2 and s["first_day"] == "2026-12-03"
    assert len(s["daily"]) == 7
    assert s["daily"][-1] == {"date": "2026-12-09", "total": 1, "not_food": 0, "uncertain": 0}
    assert s["daily"][0]["not_food"] == 1


def test_summarize_empty():
    s = summarize([], TODAY, 30, TZ)
    assert s["total"] == 0 and s["save_rate"] is None and s["menus"] == [] and len(s["daily"]) == 30
