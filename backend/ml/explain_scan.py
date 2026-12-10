"""ดูทีละขั้นว่ารูป 1 รูปผ่านระบบสแกนอย่างไร (ใช้ซ้อมอธิบายโค้ด ไม่ได้ใช้ในแอป)

ทำตามลำดับเดียวกับ POST /api/analyze ใน main.py และใช้ฟังก์ชัน/เกณฑ์ตัวเดียวกัน
(image_quality.py, food_gate.py) แต่พิมพ์ค่ากลางทางทุกขั้นออกมาให้ดู
ไม่แตะฐานข้อมูล ไม่ต้องเปิด backend

ใช้ (ในโฟลเดอร์ C:\\nutrition-backend):
    python ml/explain_scan.py รูป.jpg
    python ml/explain_scan.py รูป1.jpg รูป2.jpg
    python ml/explain_scan.py "%USERPROFILE%\\Downloads\\test_food"      (ทุกรูปในโฟลเดอร์)
"""
import argparse
import math
import sys
from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from food_gate import (  # noqa: E402
    FOOD_THRESHOLD,
    PERSON_BLOCK_AREA,
    PERSON_MIN_CONF,
    PERSON_WARN_AREA,
    decide,
    largest_person_area,
)
from image_quality import (  # noqa: E402
    BLUR_MIN_VARIANCE,
    BRIGHT_MAX_CLIPPED,
    CONFIDENT_MIN,
    DARK_MAX_MEAN,
    MIN_SIDE_PX,
    assess,
    prediction_status,
)

MODELS = ROOT / "models"
IMG_EXT = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}
LINE = "─" * 64


def mark(bad: bool) -> str:
    return "✗ ไม่ผ่าน" if bad else "✓ ผ่าน"


def bar(p: float, width: int = 30) -> str:
    return "█" * round(p * width)


def explain(path: Path, cls_model, gate_model, person_model) -> None:
    image = ImageOps.exif_transpose(Image.open(path)).convert("RGB")
    print(f"\n{'═' * 64}\nรูป: {path.name}  ({image.width}×{image.height} px)\n{'═' * 64}")

    # ── ขั้นที่ 1: คุณภาพรูป (image_quality.assess) ──
    q = assess(image)
    print(f"\n[ขั้นที่ 1] คุณภาพรูป  (image_quality.py)\n{LINE}")
    print(f"  ความคม (variance of Laplacian) = {q.blur_variance:8.1f}   เกณฑ์ ≥ {BLUR_MIN_VARIANCE:g}     "
          f"{mark('blurry' in q.issues)}")
    print(f"  ความสว่างเฉลี่ย (0–255)        = {q.brightness:8.1f}   เกณฑ์ ≥ {DARK_MAX_MEAN:g}     "
          f"{mark('too_dark' in q.issues)}")
    print(f"  พิกเซลขาวจ้า (≥ 250)           = {q.clipped:8.1%}   เกณฑ์ ≤ {BRIGHT_MAX_CLIPPED:.0%}    "
          f"{mark('too_bright' in q.issues)}")
    print(f"  ด้านสั้นของรูป                 = {min(image.size):8d}   เกณฑ์ ≥ {MIN_SIDE_PX} px  "
          f"{mark('too_small' in q.issues)}")
    print(f"  → ปัญหา: {', '.join(q.issues) if q.issues else 'ไม่มี'}")

    # ── ขั้นที่ 2: ใช่อาหารไหม (food gate + ตรวจคน) ──
    print(f"\n[ขั้นที่ 2] ใช่อาหารไหม  (food_gate.py)\n{LINE}")
    food_prob = None
    if gate_model is not None:
        g = gate_model(image, verbose=False)[0].probs.data
        food_prob = float(g[next(i for i, n in gate_model.names.items() if n == "food")])
        print(f"  food gate: P(อาหาร) = {food_prob:.4f}   เกณฑ์ ≥ {FOOD_THRESHOLD}   "
              f"{mark(food_prob < FOOD_THRESHOLD)}")
    else:
        print("  food gate: ไม่พบ models/food-gate.pt (ข้าม)")
    boxes = []
    if person_model is not None:
        det = person_model(image, verbose=False, classes=[0])[0].boxes
        boxes = [(int(c), float(p), *map(float, xyxy)) for c, p, xyxy in zip(det.cls, det.conf, det.xyxy)]
        counted = [b for b in boxes if b[1] >= PERSON_MIN_CONF]
        print(f"  ตัวหาคน: เจอคน {len(boxes)} กรอบ, นับ {len(counted)} กรอบ (มั่นใจ ≥ {PERSON_MIN_CONF})")
    else:
        print("  ตัวหาคน: ไม่พบ models/yolo11n.pt (ข้าม)")
    area = largest_person_area(boxes, image.width, image.height)
    print(f"  คนกินพื้นที่รูป = {area:.1%}   (≥ {PERSON_WARN_AREA:.0%} เตือน, ≥ {PERSON_BLOCK_AREA:.0%} = รูปคน)")
    gate = decide(food_prob, area)
    if not gate.is_food:
        reason = "ไม่เจออาหาร" if gate.reason == "no_food" else "เป็นรูปคน"
        print(f"  → ไม่ใช่อาหาร ({gate.reason} = {reason}) ระบบหยุดตรงนี้ ไม่ทายเมนู")
        print(f"\nผลสุดท้าย: status = not_food")
        return
    print(f"  → เป็นอาหาร ไปขั้นต่อไป{' (แต่เตือนว่ามีคนในรูป)' if gate.warn_person else ''}")

    # ── ขั้นที่ 3: ทายเมนู ได้ % จาก softmax ──
    print(f"\n[ขั้นที่ 3] ทายเมนู  (models/yolo-cls.pt)\n{LINE}")
    probs = cls_model(image, verbose=False)[0].probs
    p = [float(x) for x in probs.data]
    order = sorted(range(len(p)), key=lambda i: -p[i])
    print(f"  ความน่าจะเป็นทั้ง {len(p)} เมนู (softmax: p_i = e^z_i / Σ e^z_j)")
    for rank, i in enumerate(order, 1):
        # ln(p_i) = z_i − ค่าคงที่ : เอามาให้ดูว่าคะแนนดิบต่างกันแค่ไหน ก่อนผ่าน softmax
        z = math.log(p[i]) if p[i] > 0 else float("-inf")
        print(f"  {rank:2d}. {cls_model.names[i]:<22}{p[i]:7.2%}  {bar(p[i]):<30}  ln p = {z:6.2f}")
    print(f"  รวมทุกเมนู = {sum(p):.2%}  (softmax ทำให้รวมได้ 100% เสมอ)")
    top1 = order[0]
    conf = float(probs.top1conf)
    print(f"  → อันดับ 1 = {cls_model.names[top1]} มั่นใจ {conf:.2%}  (ค่านี้คือ 'มั่นใจ X%' ในแอป)")

    # ── ขั้นที่ 4: (ในแอป) หาชื่อไทย + แคลอรี่จากตาราง foods ── สคริปต์นี้ไม่ต่อฐานข้อมูล
    print(f"\n[ขั้นที่ 4] ในแอป: เอา '{cls_model.names[top1]}' ไปหาชื่อไทยและแคลอรี่ในตาราง foods (ข้ามในสคริปต์นี้)")

    # ── ขั้นที่ 5: ตัดสิน ──
    status = prediction_status(q, conf)
    print(f"\n[ขั้นที่ 5] ตัดสิน  (image_quality.prediction_status)\n{LINE}")
    if status == "bad_image":
        why = f"รูปมีปัญหา ({', '.join(q.issues)}) → แอปบอกให้ถ่ายใหม่"
    elif status == "uncertain":
        why = f"มั่นใจ {conf:.0%} ต่ำกว่าเกณฑ์ {CONFIDENT_MIN:.0%} → แอปขึ้น 'AI ไม่ค่อยแน่ใจ'"
    else:
        why = f"รูปผ่าน และมั่นใจ {conf:.0%} ≥ {CONFIDENT_MIN:.0%} → ใช้ผลได้"
    print(f"  {why}")
    print(f"\nผลสุดท้าย: status = {status}, เมนู = {cls_model.names[top1]}")


def main() -> None:
    parser = argparse.ArgumentParser(description="ดูทีละขั้นว่ารูปผ่านระบบสแกนอย่างไร")
    parser.add_argument("paths", nargs="+", help="ไฟล์รูป หรือโฟลเดอร์")
    args = parser.parse_args()

    files: list[Path] = []
    for raw in args.paths:
        p = Path(raw).expanduser()
        if p.is_dir():
            files += sorted(f for f in p.iterdir() if f.suffix.lower() in IMG_EXT)
        elif p.is_file():
            files.append(p)
        else:
            print(f"ไม่พบ {p}")
    if not files:
        raise SystemExit("ไม่มีรูปให้ตรวจ")

    from ultralytics import YOLO  # import ช้า ให้ข้อความผิดพลาดด้านบนขึ้นก่อน

    cls_model = YOLO(str(MODELS / "yolo-cls.pt"))
    gate_path, person_path = MODELS / "food-gate.pt", MODELS / "yolo11n.pt"
    gate_model = YOLO(str(gate_path)) if gate_path.exists() else None
    person_model = YOLO(str(person_path)) if person_path.exists() else None
    for f in files:
        explain(f, cls_model, gate_model, person_model)


if __name__ == "__main__":
    main()
