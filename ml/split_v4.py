"""แบ่งชุดข้อมูลใหม่: รวมรูปทุก split ของ thai_food_v3 แล้วแบ่งใหม่ 80/10/10 ให้ทุกเมนูมีครบ train/val/test

- ไม่แตะโฟลเดอร์เดิม สร้างโฟลเดอร์ใหม่ thai_food_v4
- ตัดรูปซ้ำ (ไฟล์เหมือนกันทุก byte หรือภาพแทบเหมือนกัน) ไม่ให้รูปเดียวกันไปอยู่ทั้ง train และ test

ใช้: python split_v4.py
"""
import hashlib
import random
import shutil
from pathlib import Path

from PIL import Image

SRC = Path.home() / "Downloads" / "thai_food_v3"
DST = Path.home() / "Downloads" / "thai_food_v4"
SPLITS = ("train", "val", "test")
RATIO = (0.8, 0.1, 0.1)
SEED = 42
IMG_EXT = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}


def dhash(path: Path, size: int = 8) -> int:
    """ลายนิ้วมือภาพ: ภาพที่ย่อ/บีบอัดต่างกันแต่เป็นรูปเดียวกันจะได้ค่าเดียวกัน"""
    with Image.open(path) as im:
        g = im.convert("L").resize((size + 1, size), Image.Resampling.LANCZOS)
        px = g.tobytes()
    bits = 0
    for row in range(size):
        for col in range(size):
            left = px[row * (size + 1) + col]
            right = px[row * (size + 1) + col + 1]
            bits = (bits << 1) | (left > right)
    return bits


def main() -> None:
    if DST.exists():
        raise SystemExit(f"มีโฟลเดอร์ {DST} อยู่แล้ว ลบหรือเปลี่ยนชื่อก่อน")

    # รวมรูปของแต่ละเมนูจากทุก split
    by_class: dict[str, list[Path]] = {}
    for split in SPLITS:
        for cls_dir in sorted((SRC / split).glob("*")):
            if cls_dir.is_dir():
                files = [p for p in cls_dir.iterdir() if p.suffix.lower() in IMG_EXT]
                by_class.setdefault(cls_dir.name, []).extend(files)

    seen_md5: dict[str, Path] = {}
    seen_dhash: dict[int, Path] = {}
    dup_count = 0
    rng = random.Random(SEED)
    print(f"{'เมนู':<24}{'รูป':>6}{'ซ้ำ':>6}{'train':>7}{'val':>5}{'test':>6}")

    for cls, files in sorted(by_class.items()):
        unique: list[Path] = []
        dups = 0
        for p in sorted(files):
            md5 = hashlib.md5(p.read_bytes()).hexdigest()
            try:
                h = dhash(p)
            except OSError:
                print(f"  ข้ามไฟล์เสีย: {p}")
                continue
            if md5 in seen_md5 or h in seen_dhash:
                other = seen_md5.get(md5) or seen_dhash.get(h)
                if other.parent.name != cls:
                    print(f"  ⚠ รูปเดียวกันอยู่คนละเมนู: {p}  กับ  {other}")
                dups += 1
                continue
            seen_md5[md5] = p
            seen_dhash[h] = p
            unique.append(p)
        dup_count += dups

        rng.shuffle(unique)
        n = len(unique)
        n_val = max(1, round(n * RATIO[1]))
        n_test = max(1, round(n * RATIO[2]))
        parts = {
            "test": unique[:n_test],
            "val": unique[n_test:n_test + n_val],
            "train": unique[n_test + n_val:],
        }
        for split, items in parts.items():
            out = DST / split / cls
            out.mkdir(parents=True, exist_ok=True)
            for i, p in enumerate(items):
                shutil.copy2(p, out / f"{i:04d}_{p.name}")
        print(f"{cls:<24}{len(files):>6}{dups:>6}{len(parts['train']):>7}{len(parts['val']):>5}{len(parts['test']):>6}")

    print(f"\nตัดรูปซ้ำ {dup_count} รูป  เสร็จแล้วที่ {DST}")


if __name__ == "__main__":
    main()
