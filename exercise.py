"""
แคลอรี่ที่เผาผลาญจากการออกกำลังกาย (คำนวณล้วน ไม่แตะฐานข้อมูล ทดสอบได้)

รายการกิจกรรมเก็บในตาราง activities (migration 012) แอดมินเพิ่ม/แก้/ปิดได้จากหน้าแอดมิน
DEFAULT_ACTIVITIES ข้างล่างคือ 20 กิจกรรมตั้งต้น (ใส่ลงตารางตอนรัน migration)
และใช้แทนตารางถ้ายังไม่ได้รัน migration สูตรคำนวณยังอยู่ในโค้ด แอดมินแก้ไม่ได้

สูตร: kcal = (MET - 1) x น้ำหนักตัว (กก.) x เวลา (ชั่วโมง)
  1 MET = พลังงานตอนนั่งพัก ประมาณ 1 kcal ต่อน้ำหนักตัว 1 กก. ต่อชั่วโมง
  ลบ 1 ออก = นับเฉพาะพลังงานที่ใช้ "เพิ่ม" จากตอนพัก เพราะพลังงานตอนพักอยู่ใน TDEE (แคลต่อวัน) แล้ว
  ไม่ลบ = นับซ้ำ แอปจะให้กินคืนมากเกินจริง
  (ตรงกับนิยาม exercise energy expenditure ของ IOC REDs: พลังงานที่ใช้เพิ่มจากกิจกรรมปกติ)

ค่า MET มาจาก 2024 Adult Compendium of Physical Activities
  Herrmann SD, et al. J Sport Health Sci. 2024;13(1):6-12. doi:10.1016/j.jshs.2023.10.010
  https://pacompendium.com/adult-compendium/
ตัวเลขในวงเล็บท้ายแต่ละรายการคือรหัสกิจกรรมใน Compendium
"""

from __future__ import annotations

import re
from dataclasses import dataclass

MIN_MINUTES = 1
MAX_MINUTES = 600  # 10 ชั่วโมงต่อครั้ง

# ขอบเขตที่แอดมินใส่ได้ (MET ต้องมากกว่า 1 ไม่งั้นสูตรได้ 0 หรือติดลบ, 25 = สูงสุดใน Compendium โดยประมาณ)
MIN_MET_EXCLUSIVE = 1.0
MAX_MET = 25.0
KEY_PATTERN = r"^[a-z][a-z0-9_]{1,29}$"          # รหัสกิจกรรม เช่น walk_brisk (ระบบตั้งให้ แก้ไม่ได้)
COMPENDIUM_PATTERN = r"^[0-9]{5}$"               # รหัสกิจกรรมใน Compendium 5 หลัก
# ชื่อไอคอนที่แอปรู้จัก (แอปแปลงเป็นไอคอนจริงเอง)
ICONS = ("walk", "run", "bike", "swim", "soccer", "basketball", "racket", "volleyball",
         "combat", "yoga", "dance", "hike", "fitness")


@dataclass(frozen=True)
class Activity:
    key: str
    name_th: str
    met: float
    compendium_code: str | None
    icon: str = "fitness"
    is_active: bool = True


DEFAULT_ACTIVITIES: dict[str, Activity] = {a.key: a for a in [
    Activity("walk", "เดิน (ความเร็วปกติ)", 3.8, "17190", "walk"),
    Activity("walk_brisk", "เดินเร็ว", 4.8, "17200", "walk"),
    Activity("jogging", "วิ่งเหยาะ", 7.5, "12020", "run"),
    Activity("running", "วิ่ง (ประมาณ 10 กม./ชม.)", 9.3, "12050", "run"),
    Activity("cycling_leisure", "ปั่นจักรยาน (สบายๆ)", 4.0, "01010", "bike"),
    Activity("cycling", "ปั่นจักรยาน (ปานกลาง)", 8.0, "01030", "bike"),
    Activity("stationary_bike", "จักรยานอยู่กับที่", 6.8, "01200", "bike"),
    Activity("swimming", "ว่ายน้ำ (สบายๆ)", 6.0, "18310", "swim"),
    Activity("aerobic", "แอโรบิก", 7.3, "02000", "dance"),
    Activity("weight_training", "เวทเทรนนิ่ง", 3.5, "02054", "fitness"),
    Activity("yoga", "โยคะ", 2.3, "02150", "yoga"),
    Activity("jump_rope", "กระโดดเชือก", 11.0, "02068", "fitness"),
    Activity("elliptical", "เครื่องเดินวงรี (Elliptical)", 5.0, "02048", "fitness"),
    Activity("football", "ฟุตบอล", 7.0, "15610", "soccer"),
    Activity("futsal", "ฟุตซอล", 7.8, "15195", "soccer"),
    Activity("basketball", "บาสเกตบอล", 7.5, "15055", "basketball"),
    Activity("badminton", "แบดมินตัน", 5.5, "15030", "racket"),
    Activity("volleyball", "วอลเลย์บอล", 3.0, "15720", "volleyball"),
    Activity("table_tennis", "ปิงปอง", 4.0, "15660", "racket"),
    Activity("muay_thai", "มวยไทย", 10.3, "15430", "combat"),
]}
ACTIVITIES = DEFAULT_ACTIVITIES  # ชื่อเดิม (โค้ดเก่า/เทสต์)


def activity_from_row(row: dict) -> Activity:
    """แถวจากตาราง activities -> Activity"""
    icon = row.get("icon") or "fitness"
    return Activity(
        key=row["activity_key"],
        name_th=row["name_th"],
        met=float(row["met"]),
        compendium_code=row.get("compendium_code"),
        icon=icon if icon in ICONS else "fitness",
        is_active=bool(row.get("is_active", True)),
    )


def calories_burned(met: float, weight_kg: float, minutes: float) -> float:
    """kcal ที่ใช้เพิ่มจากตอนพัก = (MET - 1) x น้ำหนัก (กก.) x ชั่วโมง"""
    if met <= 1 or weight_kg <= 0 or minutes <= 0:
        raise ValueError("MET ต้องมากกว่า 1 และน้ำหนัก เวลาต้องมากกว่า 0")
    return round((met - 1) * weight_kg * minutes / 60, 2)


CUSTOM_KEY_PREFIX = "custom_"


def next_custom_key(existing_keys) -> str:
    """รหัสให้กิจกรรมที่แอดมินเพิ่มเอง: custom_1, custom_2, ... (ต่อจากเลขที่มากที่สุด ไม่ใช้เลขซ้ำ)"""
    numbers = [int(m.group(1)) for k in existing_keys
               if (m := re.fullmatch(rf"{CUSTOM_KEY_PREFIX}(\d+)", k))]
    return f"{CUSTOM_KEY_PREFIX}{max(numbers, default=0) + 1}"


def activity_dict(a: Activity) -> dict:
    return {"key": a.key, "name_th": a.name_th, "met": a.met, "compendium_code": a.compendium_code,
            "icon": a.icon, "is_active": a.is_active}


def activity_list(activities: dict[str, Activity] | None = None, include_inactive: bool = False) -> list[dict]:
    source = DEFAULT_ACTIVITIES if activities is None else activities
    return [activity_dict(a) for a in source.values() if include_inactive or a.is_active]
