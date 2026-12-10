"""ประเมินโมเดลตัวกรอง "อาหาร / ไม่ใช่อาหาร" และเลือกเกณฑ์ตัดสินจากข้อมูล (ไม่ได้ตั้งเอง)

วิธีเลือกเกณฑ์ (ใช้ชุด val เท่านั้น):
  รูปจะถูกปัดตกว่า "ไม่ใช่อาหาร" เมื่อ P(food) < เกณฑ์
  เลือกเกณฑ์ที่สูงที่สุดที่ยังปล่อยรูปอาหารจริงผ่านได้อย่างน้อย FOOD_RECALL_TARGET (98%)
  = กันสิ่งแปลกปลอมได้มากที่สุด โดยปัดรูปอาหารจริงตกไม่เกิน 2%
จากนั้นรายงานผลบนชุด test (ไม่ได้ใช้เลือกอะไรเลย) เป็น confusion matrix / precision / recall

ใช้ (ในโฟลเดอร์ C:\\nutrition-backend):
    python ml/eval_food_gate.py --model <best.pt> [--data Downloads/food_gate]
ผลบันทึกที่ ml/food_gate_report.json
"""
import argparse
import json
from pathlib import Path

from ultralytics import YOLO

ML_DIR = Path(__file__).parent
FOOD_RECALL_TARGET = 0.98
IMG_EXT = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}


def food_probs(model: YOLO, folder: Path) -> list[tuple[float, bool, str]]:
    """[(P(food), เป็นอาหารจริงไหม, ชื่อไฟล์)] ของทุกรูปใน folder/food และ folder/non_food"""
    food_idx = next(i for i, n in model.names.items() if n == "food")
    out = []
    for label in ("food", "non_food"):
        paths = sorted(p for p in (folder / label).iterdir() if p.suffix.lower() in IMG_EXT)
        for i in range(0, len(paths), 64):
            for p, r in zip(paths[i:i + 64], model.predict([str(x) for x in paths[i:i + 64]], verbose=False)):
                out.append((float(r.probs.data[food_idx]), label == "food", p.name))
    return out


def metrics(rows: list[tuple[float, bool, str]], t: float) -> dict:
    tp = sum(1 for p, f, _ in rows if not f and p < t)   # ไม่ใช่อาหาร ถูกปัดตก (ถูก)
    fn = sum(1 for p, f, _ in rows if not f and p >= t)  # ไม่ใช่อาหาร หลุดผ่าน
    fp = sum(1 for p, f, _ in rows if f and p < t)       # อาหารจริง ถูกปัดตก
    tn = sum(1 for p, f, _ in rows if f and p >= t)      # อาหารจริง ผ่าน (ถูก)
    total = tp + fn + fp + tn
    return {
        "threshold": round(t, 4),
        "confusion_matrix": {"non_food_blocked": tp, "non_food_passed": fn, "food_blocked": fp, "food_passed": tn},
        "accuracy": round((tp + tn) / total, 4),
        "non_food_precision": round(tp / (tp + fp), 4) if tp + fp else None,
        "non_food_recall": round(tp / (tp + fn), 4) if tp + fn else None,
        "food_recall": round(tn / (tn + fp), 4) if tn + fp else None,
    }


def choose_threshold(val: list[tuple[float, bool, str]]) -> float:
    food = sorted(p for p, f, _ in val if f)
    # ปัดตกได้ไม่เกิน 2% ของรูปอาหาร -> เกณฑ์ = ค่า P(food) ที่ percentile 2 ของรูปอาหาร
    k = int(len(food) * (1 - FOOD_RECALL_TARGET))
    return food[k] if food else 0.5


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--model", required=True)
    parser.add_argument("--data", default=str(Path.home() / "Downloads" / "food_gate"))
    args = parser.parse_args()
    model = YOLO(args.model)
    data = Path(args.data)

    val = food_probs(model, data / "val")
    t = choose_threshold(val)
    test = food_probs(model, data / "test")
    report = {
        "rule": f"ปัดตกว่าไม่ใช่อาหารเมื่อ P(food) < threshold (เลือกจาก val ให้ food recall >= {FOOD_RECALL_TARGET})",
        "val": metrics(val, t),
        "test": metrics(test, t),
        "test_at_0.5": metrics(test, 0.5),
        "test_mistakes": [n for p, f, n in test if (p < t) == f][:50],
    }
    out = ML_DIR / "food_gate_report.json"
    out.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps({k: v for k, v in report.items() if k != "test_mistakes"}, ensure_ascii=False, indent=2))
    print(f"\nบันทึกที่ {out}")


if __name__ == "__main__":
    main()
