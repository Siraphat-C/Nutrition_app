"""ย้ายรูปจากเว็บที่ตรวจด้วยตาแล้วว่าใช้ไม่ได้ ออกจาก Downloads/new_images

เหตุผลที่ทิ้ง: ไม่ใช่เมนูนั้น (เช่น ค้น "thai fried pork rice" ได้ข้าวผัด, หน้าเป็ดได้ก๋วยเตี๋ยว/แกง),
ภาพปะติด, มีตัวหนังสือ/ลายน้ำทับ, เนื้อดิบ, ภาพไม่มีจานข้าว
ย้ายไปไว้ที่ Downloads/new_images_rejected/<คลาส>/manual (ไม่ได้ลบ กู้คืนได้)

ใช้:
    python ml/clean_new_images.py           ดูว่าจะย้ายอะไร
    python ml/clean_new_images.py --apply   ย้ายจริง
"""
import argparse
import shutil
from pathlib import Path

SRC = Path.home() / "Downloads" / "new_images"
DST = Path.home() / "Downloads" / "new_images_rejected"

# ชื่อไฟล์ = web_<คลาส>_<id>.jpg
REJECT = {
    "khao_moo_daeng": [
        "0_001", "0_006", "0_009", "0_015", "0_021", "0_025", "0_028", "1_003",
        "1_005", "1_008", "1_011", "1_015", "1_017", "1_018", "1_020", "1_021",
        "1_023", "1_029", "1_031", "1_033", "2_008", "2_016", "2_017", "2_020",
        "2_023", "2_024", "2_025", "2_031", "2_032",
    ],
    "khao_na_ped": [
        "0_013", "0_015", "0_023", "0_025", "0_026", "0_031", "1_006", "1_013",
        "1_015", "1_018", "1_020", "1_032", "1_034", "2_001", "2_006", "2_011",
        "2_020", "2_021", "2_024", "2_025", "2_027", "2_028", "2_032",
    ],
    "khao_moo_tod": [
        "0_004", "0_015", "0_016", "0_024", "1_001", "1_004", "1_009", "1_010",
        "1_013", "1_014", "1_016", "1_018", "1_020", "1_021", "1_023", "1_026",
        "1_030", "1_031", "1_033", "1_034", "2_000", "2_001", "2_003", "2_004",
        "2_005", "2_007", "2_008", "2_009", "2_010", "2_011", "2_013", "2_014",
        "2_015", "2_016", "2_017", "2_018", "2_019", "2_021", "2_022", "2_023",
        "2_024", "2_025", "2_026", "2_027", "2_029", "2_030", "2_032", "2_033",
        "2_034", "1_000001", "1_000003", "1_000004", "1_000005", "1_000006", "1_000007", "1_000009",
        "1_000010", "1_000012", "1_000013", "1_000014", "1_000017", "1_000018", "1_000019", "1_000020",
    ],
    "khao_moo_kratiem": [
        "0_007", "0_010", "0_012", "0_014", "0_027", "1_024", "1_029", "1_031",
        "2_000", "2_005", "2_012", "2_013", "2_015", "2_025", "2_026", "2_027",
        "2_028", "2_031", "2_032", "2_034",
    ],
}

# รอบ 2 (fetch_images.py --more): รูปขยะเยอะกว่ารูปดี จึงระบุรูปที่ "เก็บ" แทน
# ไฟล์ web_<คลาส>_<prefix>*.jpg ที่ไม่อยู่ในรายการนี้จะถูกย้ายออกทั้งหมด
# ที่ทิ้ง: ข้าวผัด/กะเพรา/ของทอดอื่น, โรยกระเทียมเจียว (กันปนกับ khao_moo_kratiem),
# หมูกรอบ, หมูดิบ, ภาพปะติด/โฆษณา, ลายน้ำ alamy/iStock/dreamstime/getty
KEEP_ONLY = {
    "khao_moo_tod": ("m", [
        "m0_000", "m0_006", "m0_008", "m0_013", "m1_001", "m1_031", "m2_000",
        "m2_006", "m2_013", "m2_014", "m2_017", "m2_019", "m2_022", "m2_025",
        "m2_028", "m2_033", "m3_000", "m3_007", "m3_015", "m3_020", "m4_007",
        "m4_011", "m4_016", "m4_019", "m4_031",
    ]),
}


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    missing, moves = [], []
    for cls, ids in REJECT.items():
        for i in ids:
            src = SRC / cls / f"web_{cls}_{i}.jpg"
            (moves if src.exists() else missing).append((src, DST / cls / "manual" / src.name))
    for cls, (prefix, keep) in KEEP_ONLY.items():
        keep_names = {f"web_{cls}_{i}.jpg" for i in keep}
        for src in sorted((SRC / cls).glob(f"web_{cls}_{prefix}*.jpg")):
            if src.name not in keep_names:
                moves.append((src, DST / cls / "manual" / src.name))
    for cls in REJECT:
        n = sum(1 for s, _ in moves if s.parent.name == cls)
        left = len([p for p in (SRC / cls).glob("*") if p.is_file()]) - n
        print(f"{cls:18s} ย้ายออก {n:3d} | เหลือ {left}")
    if missing:
        print(f"ไม่พบ {len(missing)} ไฟล์ (อาจย้ายไปแล้ว): " + ", ".join(m.name for m, _ in missing[:5]))
    if not args.apply:
        print("\nยังไม่ได้ย้าย ถ้าถูกต้องให้รันใหม่พร้อม --apply")
        return
    for src, dst in moves:
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.move(str(src), str(dst))
    for review in SRC.glob("_review_*.jpg"):
        review.unlink()  # ภาพรวมเก่า ไม่ตรงกับรูปที่เหลือแล้ว
    print(f"\nย้ายแล้ว {len(moves)} ไฟล์ ไปที่ {DST}")


if __name__ == "__main__":
    main()
