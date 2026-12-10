"""ชุดข้อมูลสำหรับโมเดลตัวกรอง "อาหาร / ไม่ใช่อาหาร" (food gate)

แหล่งรูป
- Food-5K (EPFL): ไฟล์ 1_*.jpg = อาหาร, 0_*.jpg = ไม่ใช่อาหาร
  training -> train, validation -> val, evaluation -> test (ใช้ split เดิมของชุดข้อมูล)
- thai_food_v4: สุ่มรูป 12 เมนูของเราเข้าฝั่ง "อาหาร" (split เดิม ไม่ให้รูปเดียวกันข้าม split)
- non_food_extra (ถ้ามี): รูปที่ไม่ใช่อาหารที่ถ่ายเอง (หน้าคน มือ จานเปล่า ฯลฯ) แบ่ง 70/15/15

รูปถูกย่อให้ด้านยาวไม่เกิน 320px (โมเดลใช้ 224) ประหยัดพื้นที่และเทรนเร็วขึ้น
ไม่แตะโฟลเดอร์ต้นฉบับ สร้างโฟลเดอร์ใหม่ Downloads/food_gate

ใช้: python ml/split_food_gate.py
"""
import random
from pathlib import Path

from PIL import Image, ImageOps

DOWNLOADS = Path.home() / "Downloads"
FOOD5K = DOWNLOADS / "archive" / "Food-5K"
THAI = DOWNLOADS / "thai_food_v4"
EXTRA = DOWNLOADS / "non_food_extra"
DST = DOWNLOADS / "food_gate"

FOOD5K_SPLITS = {"training": "train", "validation": "val", "evaluation": "test"}
THAI_PER_SPLIT = {"train": 600, "val": 100, "test": 100}  # ไม่ให้ฝั่งอาหารมากกว่าไม่ใช่อาหารเกินไป
EXTRA_RATIO = (0.70, 0.15, 0.15)
LONG_SIDE = 320
SEED = 42
IMG_EXT = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}


def images(folder: Path) -> list[Path]:
    return sorted(p for p in folder.rglob("*") if p.suffix.lower() in IMG_EXT)


def save_small(src: Path, dst: Path) -> bool:
    """หมุนตาม EXIF ย่อ แล้วบันทึกเป็น JPEG (รูปที่เปิดไม่ได้ข้ามไป)"""
    try:
        with Image.open(src) as im:
            im = ImageOps.exif_transpose(im).convert("RGB")
            im.thumbnail((LONG_SIDE, LONG_SIDE), Image.Resampling.LANCZOS)
            dst.parent.mkdir(parents=True, exist_ok=True)
            im.save(dst, "JPEG", quality=90)
        return True
    except (OSError, ValueError) as e:
        print(f"  ข้าม {src.name}: {e}")
        return False


def main() -> None:
    if DST.exists():
        raise SystemExit(f"มีโฟลเดอร์ {DST} อยู่แล้ว ลบหรือเปลี่ยนชื่อก่อน")
    if not FOOD5K.exists():
        raise SystemExit(f"ไม่พบ {FOOD5K} (แตก archive.zip ก่อน)")
    rng = random.Random(SEED)
    count: dict[tuple[str, str], int] = {}

    def put(src: Path, split: str, label: str, prefix: str) -> None:
        if save_small(src, DST / split / label / f"{prefix}_{src.stem}.jpg"):
            count[(split, label)] = count.get((split, label), 0) + 1

    # 1) Food-5K
    for folder, split in FOOD5K_SPLITS.items():
        for p in images(FOOD5K / folder):
            label = "food" if p.name.startswith("1_") else "non_food"
            put(p, split, label, "f5k")
        print(f"Food-5K {folder} -> {split} เสร็จ")

    # 2) อาหารไทย 12 เมนู (ฝั่งอาหาร)
    if THAI.exists():
        for split, n in THAI_PER_SPLIT.items():
            pool = images(THAI / split)
            for p in rng.sample(pool, min(n, len(pool))):
                put(p, split, "food", f"thai_{p.parent.name}")
        print("thai_food_v4 เสร็จ")
    else:
        print(f"ไม่พบ {THAI} ข้ามรูปอาหารไทย")

    # 3) รูปไม่ใช่อาหารที่ถ่ายเอง
    if EXTRA.exists():
        pool = images(EXTRA)
        rng.shuffle(pool)
        n_train = round(len(pool) * EXTRA_RATIO[0])
        n_val = round(len(pool) * EXTRA_RATIO[1])
        for i, p in enumerate(pool):
            split = "train" if i < n_train else "val" if i < n_train + n_val else "test"
            put(p, split, "non_food", f"extra{i:04d}")
        print(f"non_food_extra {len(pool)} รูป เสร็จ")
    else:
        print(f"ไม่พบ {EXTRA} (ยังไม่มีรูปที่ถ่ายเอง) ข้ามไปก่อน")

    print(f"\nสร้างที่ {DST}")
    for split in ("train", "val", "test"):
        food = count.get((split, "food"), 0)
        non = count.get((split, "non_food"), 0)
        print(f"  {split:5s}  food={food:5d}  non_food={non:5d}")


if __name__ == "__main__":
    main()
