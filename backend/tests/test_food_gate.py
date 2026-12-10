from food_gate import FOOD_THRESHOLD, decide, largest_person_area


def test_low_food_prob_is_not_food():
    r = decide(FOOD_THRESHOLD - 0.01, 0.0)
    assert not r.is_food and r.reason == "no_food"


def test_food_passes():
    r = decide(0.99, 0.0)
    assert r.is_food and r.reason is None and not r.warn_person


def test_big_person_blocks_even_if_gate_says_food():
    r = decide(0.99, 0.6)
    assert not r.is_food and r.reason == "person"


def test_some_person_only_warns():
    r = decide(0.99, 0.35)
    assert r.is_food and r.warn_person


def test_no_gate_model_uses_person_check_only():
    assert decide(None, 0.1).is_food
    assert not decide(None, 0.7).is_food


def test_largest_person_area_ignores_other_classes_and_low_conf():
    boxes = [
        (0, 0.9, 0, 0, 50, 50),     # คน 25%
        (0, 0.3, 0, 0, 100, 100),   # คนแต่ไม่มั่นใจ ไม่นับ
        (45, 0.9, 0, 0, 100, 100),  # bowl ไม่นับ
    ]
    assert largest_person_area(boxes, 100, 100) == 0.25
    assert largest_person_area([], 100, 100) == 0.0
