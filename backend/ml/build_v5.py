"""สร้างชุดข้อมูล thai_food_v5 = thai_food_v4 + รูปใหม่จาก Downloads/new_images

กติกา
- ไม่แตะ thai_food_v4 (คัดลอกทั้งโฟลเดอร์ไปเป็น v5 ก่อน)
- ชุด test ของ v5 = ชุด test ของ v4 เหมือนเดิมทุกรูป จึงเทียบผล v4 กับ v5 ได้ตรงๆ
- รูปใหม่ลงเฉพาะ train / val (85 / 15) แบ่งแบบสุ่มด้วย seed คงที่
- ตัดรูปใหม่ที่ซ้ำกับรูปใดๆ ใน v4 (ทุก split โดยเฉพาะ test) หรือซ้ำกันเอง (md5 + dHash ห่างไม่เกิน 6 บิต)
- รูปจาก Roboflow ที่มาจากรูปต้นฉบับเดียวกัน (ชื่อก่อน ".rf." ตรงกัน) เก็บไว้รูปเดียว
  เพราะเป็นรูปเดิมที่ถูกหมุน/ปรับแสง ถ้าเก็บหมดโมเดลจะเห็นรูปเดียวซ้ำหลายครั้ง
- รูปจากเว็บใช้เพื่อเทรนเท่านั้น ห้ามนำไปใช้ในแอปหรือรายงาน

ใช้ (ในโฟลเดอร์ C:\\nutrition-backend):
    python ml/build_v5.py
แล้วเทรน:
    python ml/train.py --data "%USERPROFILE%\\Downloads\\thai_food_v5" --name thai-food-v5
"""
import hashlib
import random
import shutil
from pathlib import Path

from PIL import Image

DOWNLOADS = Path.home() / "Downloads"
V4 = DOWNLOADS / "thai_food_v4"
V5 = DOWNLOADS / "thai_food_v5"
NEW = DOWNLOADS / "new_images"
VAL_RATIO = 0.15
SEED = 42
DHASH_MAX_DIST = 6
IMG_EXT = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}


def dhash(path: Path, size: int = 8) -> int:
    with Image.open(path) as im:
        g = im.convert("L").resize((size + 1, size), Image.Resampling.LANCZOS)
        px = g.tobytes()
    bits = 0
    for row in range(size):
        for col in range(size):
            bits = (bits << 1) | (px[row * (size + 1) + col] > px[row * (size + 1) + col + 1])
    return bits


def near(h: int, hashes: list[int]) -> bool:
    return any(bin(h ^ x).count("1") <= DHASH_MAX_DIST for x in hashes)


def images(folder: Path) -> list[Path]:
    return sorted(p for p in folder.iterdir()
                  if p.is_file() and p.suffix.lower() in IMG_EXT and not p.name.startswith("_review"))


def count(root: Path, split: str, cls: str) -> int:
    d = root / split / cls
    return len(images(d)) if d.is_dir() else 0


def main() -> None:
    if not V4.is_dir():
        raise SystemExit(f"ไม่พบ {V4}")
    if V5.exists():
        raise SystemExit(f"มีโฟลเดอร์ {V5} อยู่แล้ว ลบหรือเปลี่ยนชื่อก่อน")
    classes_v4 = {p.name for p in (V4 / "train").iterdir() if p.is_dir()}
    new_classes = sorted(p.name for p in NEW.iterdir() if p.is_dir()) if NEW.is_dir() else []
    unknown = [c for c in new_classes if c not in classes_v4]
    if unknown:
        raise SystemExit(f"ชื่อเมนูใน new_images ไม่ตรงกับ v4: {unknown}")

    print("กำลังอ่านรูปใน v4 (กันรูปซ้ำ)...")
    md5s: set[str] = set()
    hashes: list[int] = []
    for p in V4.rglob("*"):
        if p.is_file() and p.suffix.lower() in IMG_EXT:
            md5s.add(hashlib.md5(p.read_bytes()).hexdigest())
            try:
                hashes.append(dhash(p))
            except OSError:
                pass

    print(f"กำลังคัดลอก {V4.name} -> {V5.name} ...")
    shutil.copytree(V4, V5)

    rng = random.Random(SEED)
    print(f"\n{'เมนู':<20}{'ใหม่':>6}{'rf ซ้ำ':>8}{'ซ้ำ v4':>8}{'เสีย':>6}"
          f"{'+train':>8}{'+val':>6}{'train v5':>10}{'val v5':>8}{'test':>6}")
    for cls in new_classes:
        files = images(NEW / cls)
        stats = {"rf": 0, "dup": 0, "broken": 0}
        seen_rf: set[str] = set()
        kept: list[Path] = []
        for p in files:
            if ".rf." in p.name:
                origin = p.name.split(".rf.")[0]
                if origin in seen_rf:
                    stats["rf"] += 1
                    continue
                seen_rf.add(origin)
            try:
                md5 = hashlib.md5(p.read_bytes()).hexdigest()
                h = dhash(p)
            except OSError:
                stats["broken"] += 1
                continue
            if md5 in md5s or near(h, hashes):
                stats["dup"] += 1
                continue
            md5s.add(md5)
            hashes.append(h)
            kept.append(p)

        rng.shuffle(kept)
        n_val = round(len(kept) * VAL_RATIO)
        parts = {"val": kept[:n_val], "train": kept[n_val:]}
        for split, items in parts.items():
            out = V5 / split / cls
            out.mkdir(parents=True, exist_ok=True)
            for i, p in enumerate(items):
                shutil.copy2(p, out / f"new_{i:04d}_{p.stem[:60]}{p.suffix.lower()}")
        print(f"{cls:<20}{len(files):>6}{stats['rf']:>8}{stats['dup']:>8}{stats['broken']:>6}"
              f"{len(parts['train']):>8}{len(parts['val']):>6}"
              f"{count(V5, 'train', cls):>10}{count(V5, 'val', cls):>8}{count(V5, 'test', cls):>6}")

    print(f"\nเสร็จแล้วที่ {V5}  (ชุด test เหมือน v4 ทุกรูป)")


if __name__ == "__main__":
    main()
