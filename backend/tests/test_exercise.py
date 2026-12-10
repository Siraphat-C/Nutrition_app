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


def test_default_activities_have_known_icons():
    from exercise import DEFAULT_ACTIVITIES, ICONS
    assert len(DEFAULT_ACTIVITIES) == 20
    assert all(a.icon in ICONS and a.is_active for a in DEFAULT_ACTIVITIES.values())


def test_activity_from_row_and_inactive_filter():
    from exercise import activity_from_row
    rows = [
        {"activity_key": "zumba", "name_th": "ซุมบ้า", "met": "6.5", "compendium_code": "03025",
         "icon": "dance", "is_active": True},
        {"activity_key": "old", "name_th": "เลิกใช้", "met": 3, "compendium_code": None,
         "icon": "unknown_icon", "is_active": False},
    ]
    acts = {r["activity_key"]: activity_from_row(r) for r in rows}
    assert acts["zumba"].met == 6.5 and acts["zumba"].icon == "dance"
    assert acts["old"].icon == "fitness"          # ไอคอนที่แอปไม่รู้จัก ใช้ไอคอนตั้งต้น
    assert [a["key"] for a in activity_list(acts)] == ["zumba"]
    assert [a["key"] for a in activity_list(acts, include_inactive=True)] == ["zumba", "old"]


def test_next_custom_key():
    from exercise import next_custom_key
    assert next_custom_key(["walk", "yoga"]) == "custom_1"
    assert next_custom_key(["walk", "custom_1", "custom_7", "custom_x"]) == "custom_8"
    assert next_custom_key([]) == "custom_1"
