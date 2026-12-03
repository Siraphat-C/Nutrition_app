import pytest

from exercise import ACTIVITIES, MAX_MINUTES, activity_list, calories_burned


def test_calories_burned_formula():
    # 60 กก. วิ่ง (MET 9.3) 30 นาที = (9.3 - 1) x 60 x 0.5 = 249 kcal
    assert calories_burned(9.3, 60, 30) == 249.0
    # 70 กก. เดิน (MET 3.8) 1 ชั่วโมง = 2.8 x 70 = 196 kcal
    assert calories_burned(3.8, 70, 60) == 196.0


def test_calories_burned_rejects_zero():
    with pytest.raises(ValueError):
        calories_burned(5.0, 60, 0)
    with pytest.raises(ValueError):
        calories_burned(1.0, 60, 30)   # MET 1 = นั่งพัก ไม่ใช่การออกกำลังกาย


def test_activity_list_matches_compendium_values():
    items = {a["key"]: a for a in activity_list()}
    assert items["running"]["met"] == 9.3 and items["running"]["compendium_code"] == "12050"
    assert items["walk"]["met"] == 3.8
    assert len(items) == len(ACTIVITIES)
    assert all(1 < a.met <= 12 for a in ACTIVITIES.values())
    assert MAX_MINUTES == 600
