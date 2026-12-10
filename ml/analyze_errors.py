"""วิเคราะห์จุดอ่อนของโมเดลจำแนกเมนู: เมนูไหนแม่นน้อย ทายสลับกับเมนูไหน และรูปแบบไหนที่ทายผิด

ทำอะไร
1. ให้โมเดลทายทุกรูปในชุด val และ test (รูปที่โมเดลไม่เคยเห็นตอนเทรน)
2. ความแม่นยำรายเมนู + ความมั่นใจเฉลี่ย + จำนวนรูปที่มั่นใจต่ำ
3. confusion matrix (แถว = เมนูจริง, คอลัมน์ = เมนูที่ทาย) และคู่เมนูที่ทายสลับกันบ่อย
4. ภาพรวมรูปที่ทายผิด/มั่นใจต่ำ (contact sheet) ดูด้วยตาว่ามีอะไรเหมือนกัน เช่น ซอสกลบ มุมกล้อง แสง

ใช้ (ในโฟลเดอร์ C:\\nutrition-backend):
    python ml/analyze_errors.py
    python ml/analyze_errors.py --model models/yolo-cls.pt --data "%USERPROFILE%\\Downloads\\thai_food_v4"
ผลอยู่ที่ ml/runs/error-analysis/ (summary.txt, per_class.csv, confusion_*.csv, mistakes.csv, sheet_*.jpg)
"""
import argparse
import csv
from collections import Counter, defaultdict
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps
from ultralytics import YOLO

BACKEND = Path(__file__).resolve().parent.parent
IMG_EXT = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}
THUMB = 200
SHEET_COLS = 6
SHEET_MAX = 48  # รูปต่อแผ่น


def predict_split(model: YOLO, folder: Path) -> list[dict]:
    rows = []
    for cls_dir in sorted(p for p in folder.iterdir() if p.is_dir()):
        paths = sorted(p for p in cls_dir.iterdir() if p.suffix.lower() in IMG_EXT)
        for i in range(0, len(paths), 64):
            batch = paths[i:i + 64]
            for path, r in zip(batch, model.predict([str(p) for p in batch], verbose=False)):
                top = list(r.probs.top5)
                conf = [float(c) for c in r.probs.top5conf]
                rows.append({
                    "split": folder.name,
                    "true": cls_dir.name,
                    "pred": model.names[top[0]],
                    "conf": conf[0],
                    "second": model.names[top[1]] if len(top) > 1 else "",
                    "second_conf": conf[1] if len(conf) > 1 else 0.0,
                    "path": str(path),
                })
    return rows


def contact_sheet(rows: list[dict], out: Path, title: str) -> None:
    rows = rows[:SHEET_MAX]
    if not rows:
        return
    n_rows = (len(rows) + SHEET_COLS - 1) // SHEET_COLS
    cell_h = THUMB + 36
    sheet = Image.new("RGB", (SHEET_COLS * THUMB, n_rows * cell_h + 24), "white")
    draw = ImageDraw.Draw(sheet)
    draw.text((6, 4), title, fill="black")
    for i, r in enumerate(rows):
        x, y = (i % SHEET_COLS) * THUMB, (i // SHEET_COLS) * cell_h + 24
        try:
            with Image.open(r["path"]) as im:
                thumb = ImageOps.fit(ImageOps.exif_transpose(im).convert("RGB"), (THUMB - 4, THUMB - 4))
            sheet.paste(thumb, (x + 2, y))
        except OSError:
            pass
        ok = r["true"] == r["pred"]
        draw.text((x + 3, y + THUMB - 2), f"T {r['true'][:28]}", fill="black")
        draw.text((x + 3, y + THUMB + 12), f"P {r['pred'][:22]} {r['conf']:.2f}",
                  fill=(0, 120, 0) if ok else (200, 0, 0))
    sheet.save(out, quality=88)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--model", default=str(BACKEND / "models" / "yolo-cls.pt"))
    parser.add_argument("--data", default=str(Path.home() / "Downloads" / "thai_food_v4"))
    parser.add_argument("--splits", nargs="+", default=["val", "test"])
    parser.add_argument("--low", type=float, default=0.6, help="ความมั่นใจต่ำกว่านี้ถือว่ามั่นใจต่ำ")
    parser.add_argument("--out", default=str(BACKEND / "ml" / "runs" / "error-analysis"))
    args = parser.parse_args()

    model = YOLO(args.model)
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    data = Path(args.data)
    rows = [r for s in args.splits for r in predict_split(model, data / s)]
    classes = sorted({r["true"] for r in rows})

    # 1) รายเมนู
    per = defaultdict(lambda: {"n": 0, "correct": 0, "conf_sum": 0.0, "low": 0})
    for r in rows:
        c = per[r["true"]]
        c["n"] += 1
        c["correct"] += r["true"] == r["pred"]
        c["conf_sum"] += r["conf"]
        c["low"] += r["conf"] < args.low
    table = sorted(
        ((k, v["n"], v["correct"] / v["n"], v["conf_sum"] / v["n"], v["low"]) for k, v in per.items()),
        key=lambda t: t[2],
    )
    with open(out / "per_class.csv", "w", newline="", encoding="utf-8-sig") as f:
        w = csv.writer(f)
        w.writerow(["menu", "images", "accuracy", "mean_confidence", f"low_conf(<{args.low})"])
        for k, n, acc, mc, low in table:
            w.writerow([k, n, f"{acc:.3f}", f"{mc:.3f}", low])

    # 2) confusion matrix แยกตาม split + คู่ที่สลับกันบ่อย
    for s in args.splits:
        cm = Counter((r["true"], r["pred"]) for r in rows if r["split"] == s)
        with open(out / f"confusion_{s}.csv", "w", newline="", encoding="utf-8-sig") as f:
            w = csv.writer(f)
            w.writerow(["true \\ pred"] + classes)
            for t in classes:
                w.writerow([t] + [cm.get((t, p), 0) for p in classes])
    pairs = Counter((r["true"], r["pred"]) for r in rows if r["true"] != r["pred"]).most_common(10)

    # 3) รูปที่ทายผิด/มั่นใจต่ำ
    bad = sorted((r for r in rows if r["true"] != r["pred"] or r["conf"] < args.low), key=lambda r: r["conf"])
    with open(out / "mistakes.csv", "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=["split", "true", "pred", "conf", "second", "second_conf", "path"])
        w.writeheader()
        for r in bad:
            w.writerow({**r, "conf": f"{r['conf']:.3f}", "second_conf": f"{r['second_conf']:.3f}"})
    contact_sheet([r for r in bad if r["true"] != r["pred"]], out / "sheet_wrong.jpg",
                  "WRONG (T = true, P = predicted + confidence)")
    contact_sheet([r for r in bad if r["true"] == r["pred"]], out / "sheet_low_conf.jpg",
                  f"CORRECT but confidence < {args.low}")
    for k, *_ in table[:3]:  # 3 เมนูที่แม่นน้อยที่สุด: ดูทุกรูปที่มีปัญหาของเมนูนั้น
        contact_sheet([r for r in bad if r["true"] == k], out / f"sheet_menu_{k}.jpg", f"menu: {k}")

    # สรุป
    total = len(rows)
    correct = sum(r["true"] == r["pred"] for r in rows)
    lines = [
        f"model: {args.model}",
        f"data: {data} ({', '.join(args.splits)})  images: {total}  accuracy: {correct / total:.3f}",
        "",
        f"{'menu':28s} {'imgs':>5s} {'acc':>6s} {'conf':>6s} {'low':>4s}",
        *[f"{k:28s} {n:5d} {acc:6.1%} {mc:6.2f} {low:4d}" for k, n, acc, mc, low in table],
        "",
        "ทายสลับบ่อย (จริง -> ทาย : จำนวน):",
        *[f"  {t} -> {p} : {c}" for (t, p), c in pairs],
        "",
        f"ผลทั้งหมดอยู่ที่ {out}",
    ]
    (out / "summary.txt").write_text("\n".join(lines), encoding="utf-8")
    print("\n".join(lines))


if __name__ == "__main__":
    main()
