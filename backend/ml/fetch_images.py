"""ดาวน์โหลดรูปอาหารจาก Bing อัตโนมัติ แล้วกรองเบื้องต้น (ใช้เพื่อการศึกษาเท่านั้น)

ขั้นตอน
1. ค้นรูปตามคำค้นของแต่ละเมนู (ไทย + อังกฤษ) ด้วย DuckDuckGo (ddgs) แล้วดาวน์โหลดเอง
2. กรองอัตโนมัติ:
   - เปิดไม่ได้ / เล็กกว่า 224px -> ทิ้ง
   - ซ้ำกันเอง หรือซ้ำกับรูปที่มีอยู่แล้วใน thai_food_v4 (dHash) -> ทิ้ง
   - โมเดลตัวกรอง food-gate บอกว่าไม่ใช่อาหาร -> ทิ้ง
3. รูปที่ผ่านไปอยู่ที่ Downloads/new_images/<คลาส>/ (ขึ้นต้น web_)
   รูปที่ถูกทิ้งอยู่ที่ Downloads/new_images_rejected/ (ดูได้ว่าทิ้งเพราะอะไร)
4. สร้างภาพรวม Downloads/new_images/_review_<คลาส>.jpg ไว้ตรวจด้วยตาก่อนเทรน

ติดตั้งครั้งแรก:  pip install ddgs requests
ใช้:              python ml/fetch_images.py              (ทุกเมนู เมนูละ ~80 รูปก่อนกรอง)
                  python ml/fetch_images.py --per-query 30 --only khao_na_ped
                  python ml/fetch_images.py --more --only khao_moo_tod   (รอบ 2: คำค้นชุด QUERIES_MORE)
"""
import argparse
import io
import tempfile
from pathlib import Path

import requests

from PIL import Image, ImageDraw, ImageOps

DOWNLOADS = Path.home() / "Downloads"
OUT = DOWNLOADS / "new_images"
REJECT = DOWNLOADS / "new_images_rejected"
EXISTING = DOWNLOADS / "thai_food_v4"
GATE_MODEL = Path(__file__).resolve().parent.parent / "models" / "food-gate.pt"
GATE_THRESHOLD = 0.9464  # เกณฑ์เดียวกับ food_gate.py
MIN_SIDE = 224
DHASH_MAX_DIST = 6       # ต่างกันไม่เกิน 6 บิต (จาก 64) ถือว่ารูปเดียวกัน
IMG_EXT = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}

QUERIES = {
    "khao_moo_daeng": ["ข้าวหมูแดง", "ข้าวหมูแดง รีวิว", "khao moo daeng red pork rice"],
    "khao_na_ped": ["ข้าวหน้าเป็ด", "ข้าวเป็ดย่าง", "thai roast duck rice"],
    "khao_moo_tod": ["ข้าวหมูทอด", "หมูทอดราดข้าว", "thai fried pork rice"],
    "khao_moo_kratiem": ["ข้าวหมูทอดกระเทียม", "ข้าวหมูกระเทียม", "thai garlic pork rice"],
}

# รอบ 2: คำค้นเจาะจงขึ้น (รอบแรก "thai fried pork rice" ได้ข้าวผัดมาเกือบหมด)
# เลี่ยงคำว่า "กระเทียม" เพราะจะได้รูปของคลาส khao_moo_kratiem ปนมา
QUERIES_MORE = {
    "khao_moo_tod": [
        "หมูทอด ข้าวสวย",
        "ข้าวหมูทอด ร้านอาหารตามสั่ง",
        "หมูทอด จานเดียว",
        "moo tod thai deep fried pork",
        "thai deep fried pork slices with steamed rice",
    ],
}


def dhash(img: Image.Image, size: int = 8) -> int:
    g = img.convert("L").resize((size + 1, size), Image.Resampling.LANCZOS)
    px = g.tobytes()
    bits = 0
    for row in range(size):
        for col in range(size):
            bits = (bits << 1) | (px[row * (size + 1) + col] > px[row * (size + 1) + col + 1])
    return bits


def near(h: int, hashes: list[int]) -> bool:
    return any(bin(h ^ x).count("1") <= DHASH_MAX_DIST for x in hashes)


def known_hashes() -> list[int]:
    """รูปที่มีอยู่แล้ว (thai_food_v4 ทุก split + new_images) ไม่เอารูปเดิมซ้ำ"""
    hashes = []
    for root in (EXISTING, OUT):
        if not root.exists():
            continue
        for p in root.rglob("*"):
            if p.suffix.lower() in IMG_EXT and not p.name.startswith("_review"):
                try:
                    with Image.open(p) as im:
                        hashes.append(dhash(im))
                except OSError:
                    pass
    return hashes


def review_sheet(paths: list[Path], out: Path, title: str) -> None:
    if not paths:
        return
    t, cols = 220, 6
    rows = (len(paths) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * t, rows * (t + 18) + 20), "white")
    d = ImageDraw.Draw(sheet)
    d.text((4, 4), title, fill="black")
    for i, p in enumerate(paths):
        x, y = (i % cols) * t, (i // cols) * (t + 18) + 20
        with Image.open(p) as im:
            sheet.paste(ImageOps.fit(im.convert("RGB"), (t - 4, t - 4)), (x + 2, y))
        d.text((x + 3, y + t - 2), p.name[:34], fill="black")
    sheet.save(out, quality=85)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--per-query", type=int, default=40, help="จำนวนรูปที่ขอต่อคำค้น (ก่อนกรอง)")
    parser.add_argument("--only", nargs="*", help="เฉพาะคลาสนี้")
    parser.add_argument("--more", action="store_true", help="ใช้คำค้นรอบ 2 (QUERIES_MORE)")
    args = parser.parse_args()
    queries_by_cls = QUERIES_MORE if args.more else QUERIES
    tag = "m" if args.more else ""  # กันชื่อไฟล์ชนกับรูปรอบแรก

    from ddgs import DDGS  # pip install ddgs
    from ultralytics import YOLO

    gate = YOLO(str(GATE_MODEL)) if GATE_MODEL.exists() else None
    food_idx = next(i for i, n in gate.names.items() if n == "food") if gate else None
    print("กำลังอ่านรูปที่มีอยู่แล้ว (กันรูปซ้ำ)...")
    hashes = known_hashes()

    for cls, queries in queries_by_cls.items():
        if args.only and cls not in args.only:
            continue
        kept, stats = [], {"ok": 0, "small": 0, "dup": 0, "not_food": 0, "broken": 0}
        with tempfile.TemporaryDirectory() as tmp:
            for qi, q in enumerate(queries):
                try:
                    results = list(DDGS().images(q, max_results=args.per_query, type_image="photo"))
                except Exception as e:
                    print(f"  ค้น '{q}' ไม่ได้: {e}")
                    continue
                print(f"  '{q}': เจอ {len(results)} รูป กำลังดาวน์โหลด...")
                for ri, r in enumerate(results):
                    p = Path(tmp) / f"{qi}_{ri:03d}"
                    reason = None
                    try:
                        resp = requests.get(r["image"], timeout=10, headers={"User-Agent": "Mozilla/5.0"})
                        resp.raise_for_status()
                        with Image.open(io.BytesIO(resp.content)) as im:
                            im = ImageOps.exif_transpose(im).convert("RGB")
                    except Exception:
                        stats["broken"] += 1
                        continue
                    h = dhash(im)
                    if min(im.size) < MIN_SIDE:
                        reason = "small"
                    elif near(h, hashes):
                        reason = "dup"
                    elif gate is not None:
                        prob = float(gate(im, verbose=False)[0].probs.data[food_idx])
                        if prob < GATE_THRESHOLD:
                            reason = "not_food"
                    name = f"web_{cls}_{tag}{p.stem}.jpg"
                    if reason:
                        stats[reason] += 1
                        (REJECT / cls / reason).mkdir(parents=True, exist_ok=True)
                        im.save(REJECT / cls / reason / name, quality=92)
                        continue
                    hashes.append(h)
                    (OUT / cls).mkdir(parents=True, exist_ok=True)
                    im.save(OUT / cls / name, quality=92)
                    kept.append(OUT / cls / name)
                    stats["ok"] += 1
        review_sheet(kept, OUT / f"_review_{cls}{'_' + tag if tag else ''}.jpg", f"{cls}: {len(kept)} new images (check by eye)")
        print(f"{cls:18s} ผ่าน {stats['ok']:3d} | เล็ก {stats['small']} ซ้ำ {stats['dup']} "
              f"ไม่ใช่อาหาร {stats['not_food']} เปิดไม่ได้ {stats['broken']}")
    print(f"\nรูปที่ผ่าน: {OUT}\nรูปที่ทิ้ง: {REJECT}\nภาพรวมไว้ตรวจ: {OUT}\\_review_*.jpg")


if __name__ == "__main__":
    main()
