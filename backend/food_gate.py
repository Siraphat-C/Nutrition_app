"""ตัวกรองก่อนจำแนกเมนู: รูปนี้เป็นอาหารไหม (กันหน้าคน มือ โทรศัพท์ ฯลฯ)

ชั้นที่ 1: โมเดล food gate (YOLO11n-cls 2 คลาส: food / non_food)
  เทรนจาก Food-5K (EPFL) + รูป 12 เมนูของเรา ด้วย ml/split_food_gate.py และ ml/train.py
  เกณฑ์ FOOD_THRESHOLD เลือกจากชุด val ด้วย ml/eval_food_gate.py (ไม่ได้ตั้งเอง):
  ค่าสูงที่สุดที่ยังปล่อยรูปอาหารจริงผ่าน >= 98%
  ผลบนชุด test (1,100 รูป): กันสิ่งที่ไม่ใช่อาหารได้ 98.8% (494/500),
  อาหารไทย 12 เมนูผ่าน 99% (99/100), รวมอาหารทุกชนิดผ่าน 95.2% (571/600)
  รายละเอียดใน ml/food_gate_report.json

ชั้นที่ 2: ตรวจจับคน (YOLO11n detection ที่เทรนบน COCO มาแล้ว คลาส person)
  ใช้วัดว่าคนกินพื้นที่ในภาพเท่าไหร่ จากกล่องที่ใหญ่ที่สุด
  - >= PERSON_BLOCK_AREA (50%): เป็นรูปคน ไม่ใช่รูปอาหาร (เช่น เผลอใช้กล้องหน้า)
  - >= PERSON_WARN_AREA (30%): มีคนอยู่ในรูปด้วย ยังวิเคราะห์ต่อ แต่เตือนว่าอาจทายผิด
  ตัวเลข 30% / 50% ทีมตั้งเองเป็นกฎที่อธิบายได้ (คนบังครึ่งภาพ = ไม่ใช่รูปอาหาร) ไม่ใช่ค่ามาตรฐาน
"""
from __future__ import annotations

from dataclasses import dataclass

FOOD_THRESHOLD = 0.9464      # P(food) ต่ำกว่านี้ = ไม่ใช่อาหาร (จาก ml/food_gate_report.json)
PERSON_CLASS_ID = 0          # COCO: 0 = person
PERSON_MIN_CONF = 0.5        # กล่องคนที่มั่นใจไม่ถึงนี้ไม่นับ
PERSON_WARN_AREA = 0.30
PERSON_BLOCK_AREA = 0.50

NOT_FOOD_TEXT = {
    "no_food": "ไม่พบอาหารในรูป ถ่ายใหม่ให้เห็นจานอาหารชัดๆ",
    "person": "รูปนี้เป็นรูปคน ไม่ใช่รูปอาหาร ถ่ายใหม่ให้เห็นจานอาหาร",
}
PERSON_WARN_ISSUE = "person"
PERSON_WARN_TEXT = "มีคนอยู่ในรูปด้วย อาจทำให้ AI ทายผิด ถ่ายเฉพาะจานจะแม่นกว่า"


@dataclass
class GateResult:
    is_food: bool
    reason: str | None        # no_food | person (เมื่อ is_food เป็น False)
    food_prob: float | None   # None = ไม่ได้ใช้โมเดลตัวกรอง (ไม่มีไฟล์โมเดล)
    person_area: float        # สัดส่วนพื้นที่ของคนที่ใหญ่ที่สุด (0-1)
    warn_person: bool         # มีคนในรูปพอสมควร แต่ยังเป็นรูปอาหาร


def largest_person_area(boxes: list[tuple[int, float, float, float, float, float]],
                        width: int, height: int) -> float:
    """boxes = [(class_id, conf, x1, y1, x2, y2)] -> สัดส่วนพื้นที่ของกล่องคนที่ใหญ่ที่สุด"""
    image_area = max(1, width * height)
    best = 0.0
    for cls, conf, x1, y1, x2, y2 in boxes:
        if cls != PERSON_CLASS_ID or conf < PERSON_MIN_CONF:
            continue
        best = max(best, max(0.0, x2 - x1) * max(0.0, y2 - y1) / image_area)
    return min(best, 1.0)


def decide(food_prob: float | None, person_area: float) -> GateResult:
    """รวมผลสองชั้น (food_prob None = ไม่มีโมเดลตัวกรอง ใช้แค่ชั้นตรวจคน)"""
    if food_prob is not None and food_prob < FOOD_THRESHOLD:
        return GateResult(False, "no_food", food_prob, person_area, False)
    if person_area >= PERSON_BLOCK_AREA:
        return GateResult(False, "person", food_prob, person_area, False)
    return GateResult(True, None, food_prob, person_area, person_area >= PERSON_WARN_AREA)
