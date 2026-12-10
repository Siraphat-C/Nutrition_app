"""แก้ป้ายกำกับที่ผิดใน thai_food_v4 (จากการตรวจรูปที่โมเดลทายผิด ด้วย ml/analyze_errors.py)

- ย้ายรูปที่ป้ายผิดไปคลาสที่ถูก (split เดิม)
- รูปที่ไม่ใช่ 12 เมนูของเรา ย้ายออกไปไว้ที่ Downloads/removed_from_v4 (ไม่ได้ลบถาวร กู้คืนได้)
- ย้ายไฟล์ *.cache ของ ultralytics ออกด้วย ให้สร้างใหม่ตอนเทรน/วัดผลครั้งถัดไป
- บันทึกทุกการเปลี่ยนแปลงไว้ที่ Downloads/removed_from_v4/fix_log.csv

ใช้:
    python ml/fix_labels_v4.py           ดูว่าจะทำอะไร (ยังไม่แตะไฟล์)
    python ml/fix_labels_v4.py --apply   ทำจริง
"""
import argparse
import csv
import shutil
from pathlib import Path

DATA = Path.home() / "Downloads" / "thai_food_v4"
TRASH = Path.home() / "Downloads" / "removed_from_v4"

# (split, คลาสเดิม, ไฟล์, คลาสที่ถูก)
RELABEL = [
    ("test", "khao_na_ped", "0000_khao_na_ped_0016.jpg", "khao_moo_daeng"),    # หมูแดง กุนเชียง หมูกรอบ ไม่มีเป็ด
    ("val", "khao_pad_moo", "0014_khao_pad_moo_0042.jpg", "khao_man_kai"),     # ไก่ต้มบนข้าวมัน
    ("val", "khao_moo_tod", "0014_khao_moo_tod_0063.jpg", "khao_moo_kratiem"),  # กระเทียมเจียวโรยหน้า
]
# (split, คลาส, ไฟล์, เหตุผล)
REMOVE = [
    ("val", "khao_moo_tod", "0006_khao_moo_tod_0017.jpg", "ข้าวหมูกรอบ ไม่ใช่หมูทอด"),
    ("test", "pad_kra_pao_moo_krob", "0001_pad_kra_pao_moo_krob_0014.jpg", "ผัดพริกขิงหมูกรอบ ไม่ใช่กะเพรา"),
    ("test", "pad_kra_pao_moo_krob", "0002_pad_kra_pao_moo_krob_0005.jpg", "ผัดพริกขิงหมูกรอบ ไม่ใช่กะเพรา"),
    ("val", "khao_moo_kratiem", "0002_khao_moo_kratiem_0001.jpg", "จานรวมใหญ่ มีลายน้ำ ไม่ใช่จานข้าว"),
]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--apply", action="store_true", help="ทำจริง (ไม่ใส่ = แค่แสดง)")
    args = parser.parse_args()

    plan = []
    for split, cls, name, new_cls in RELABEL:
        src = DATA / split / cls / name
        dst = DATA / split / new_cls / f"relabel_{name}"
        plan.append(("relabel", src, dst, f"{cls} -> {new_cls}"))
    for split, cls, name, why in REMOVE:
        src = DATA / split / cls / name
        plan.append(("remove", src, TRASH / split / cls / name, why))
    for cache in DATA.glob("*.cache"):
        plan.append(("cache", cache, TRASH / cache.name, "ให้ ultralytics สร้างใหม่"))

    missing = [p for _, p, _, _ in plan if not p.exists()]
    for kind, src, dst, note in plan:
        mark = "ไม่พบไฟล์!" if src in missing else ""
        print(f"[{kind:7s}] {src.relative_to(DATA.parent)} -> {dst.relative_to(DATA.parent)}  ({note}) {mark}")
    if not args.apply:
        print("\nยังไม่ได้แตะไฟล์ ถ้าถูกต้องให้รันใหม่พร้อม --apply")
        return
    if missing:
        raise SystemExit(f"\nหยุด: ไม่พบ {len(missing)} ไฟล์ (อาจแก้ไปแล้ว) ไม่ได้แตะอะไร")
    clash = [d for _, _, d, _ in plan if d.exists()]
    if clash:
        raise SystemExit(f"\nหยุด: มีไฟล์ปลายทางอยู่แล้ว {clash[0]} ไม่ได้แตะอะไร")

    TRASH.mkdir(parents=True, exist_ok=True)
    log = TRASH / "fix_log.csv"
    new_log = not log.exists()
    with open(log, "a", newline="", encoding="utf-8-sig") as f:
        w = csv.writer(f)
        if new_log:
            w.writerow(["action", "from", "to", "note"])
        for kind, src, dst, note in plan:
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.move(str(src), str(dst))
            w.writerow([kind, str(src), str(dst), note])
    print(f"\nเสร็จ ย้าย {len(plan)} ไฟล์ บันทึกที่ {log}")


if __name__ == "__main__":
    main()
