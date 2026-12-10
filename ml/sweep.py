"""ทดลองเทรนหลายแบบต่อกัน (รันทิ้งไว้ข้ามคืน) แล้วสรุปผลเป็นตาราง

แต่ละแบบเทรนหลาย seed เพราะผลการเทรนแต่ละรอบแกว่งได้ 1-3% ต้องดูค่าเฉลี่ย ไม่ใช่รอบเดียว
ทุกแบบวัดกับชุด test เดียวกัน (test ของ v4 = test ของ v5) จึงเทียบกันได้ตรงๆ

- ผลแต่ละรอบเขียนลง ml/runs/sweep/results.csv ทันทีที่รอบนั้นเสร็จ
- ถ้าดับ/ปิดเครื่องกลางทาง รันคำสั่งเดิมซ้ำ จะข้ามรอบที่เสร็จแล้วและทำต่อ
- ถ้ารอบไหนพัง (เช่น CUDA out of memory) จะจดไว้แล้วไปรอบถัดไป

ใช้ (ในโฟลเดอร์ C:\\nutrition-backend):
    python ml/sweep.py            เทรนทุกแบบ (ประมาณ 7-8 ชั่วโมงบน GTX 1650)
    python ml/sweep.py --list     ดูรายการแบบที่จะเทรน
    python ml/sweep.py --summary  ดูตารางสรุปจากผลที่มีอยู่
"""
import argparse
import csv
import statistics
import traceback
from collections import defaultdict
from pathlib import Path

DOWNLOADS = Path.home() / "Downloads"
ML_DIR = Path(__file__).resolve().parent
OUT = ML_DIR / "runs" / "sweep"
RESULTS = OUT / "results.csv"
FIELDS = ["config", "data", "model", "imgsz", "batch", "seed", "top1", "top5", "epochs_run", "best", "error"]

# (ชื่อแบบ, dataset, โมเดลตั้งต้น, imgsz, batch, seeds) เรียงตามความสำคัญ
CONFIGS = [
    ("v4-s-224", "thai_food_v4", "yolo11s-cls.pt", 224, 32, [42, 1]),  # ฐาน: ข้อมูลเดิม
    ("v5-s-224", "thai_food_v5", "yolo11s-cls.pt", 224, 32, [1, 2]),   # seed 42 เทรนไปแล้ว ได้ 90.64%
    ("v5-s-320", "thai_food_v5", "yolo11s-cls.pt", 320, 16, [42, 1, 2]),
    ("v5-m-224", "thai_food_v5", "yolo11m-cls.pt", 224, 16, [42, 1]),
    ("v5-m-320", "thai_food_v5", "yolo11m-cls.pt", 320, 16, [42]),
]
# ผลที่ได้มาก่อนแล้ว นับรวมในตารางสรุป
KNOWN = [
    {"config": "v5-s-224", "seed": "42", "top1": "0.9064", "best": "ml/runs/thai-food-v5/weights/best.pt"},
]


def load() -> list[dict]:
    if not RESULTS.exists():
        return []
    with RESULTS.open(encoding="utf-8") as f:
        return list(csv.DictReader(f))


def append(row: dict) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    new = not RESULTS.exists()
    with RESULTS.open("a", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=FIELDS)
        if new:
            w.writeheader()
        w.writerow(row)


def summary() -> None:
    rows = KNOWN + [r for r in load() if not r.get("error")]
    by_cfg: dict[str, list[float]] = defaultdict(list)
    for r in rows:
        by_cfg[r["config"]].append(float(r["top1"]))
    print(f"\n{'แบบ':<12}{'รอบ':>5}{'เฉลี่ย':>9}{'ต่ำสุด':>9}{'สูงสุด':>9}   ทุกรอบ")
    order = [c[0] for c in CONFIGS]
    for cfg in sorted(by_cfg, key=lambda c: order.index(c) if c in order else 99):
        v = by_cfg[cfg]
        print(f"{cfg:<12}{len(v):>5}{statistics.mean(v):>9.2%}{min(v):>9.2%}{max(v):>9.2%}   "
              + ", ".join(f"{x:.2%}" for x in v))
    print("\nโมเดลในแอปตอนนี้ (v4): 92.61% กับชุด test เดียวกัน")
    print("ชุด test มี 203 รูป: ทายถูกต่างกัน 1 รูป = 0.49%")
    failed = [r for r in load() if r.get("error")]
    if failed:
        print("\nรอบที่พัง: " + ", ".join(f"{r['config']} seed {r['seed']}" for r in failed))


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--summary", action="store_true")
    args = parser.parse_args()

    jobs = [(name, data, model, imgsz, batch, seed)
            for name, data, model, imgsz, batch, seeds in CONFIGS for seed in seeds]
    if args.list:
        for j in jobs:
            print(*j)
        print(f"รวม {len(jobs)} รอบ")
        return
    if args.summary:
        summary()
        return

    from train import train  # noqa: E402 (import ช้า ให้ --list/--summary ไม่ต้องโหลด ultralytics)

    done = {(r["config"], r["seed"]) for r in load()}
    for i, (name, data, model, imgsz, batch, seed) in enumerate(jobs, 1):
        if (name, str(seed)) in done:
            print(f"[{i}/{len(jobs)}] {name} seed {seed}: ทำไปแล้ว ข้าม")
            continue
        print(f"\n{'#' * 60}\n[{i}/{len(jobs)}] {name} seed {seed}\n{'#' * 60}")
        row = {"config": name, "data": data, "model": model, "imgsz": imgsz, "batch": batch, "seed": seed}
        try:
            r = train(DOWNLOADS / data, model, 60, imgsz, batch, f"sweep/{name}-s{seed}", seed)
            row.update(top1=f"{r['top1']:.4f}", top5=f"{r['top5']:.4f}",
                       epochs_run=r["epochs_run"], best=str(r["best"]))
        except Exception as e:  # จดไว้แล้วไปต่อ ไม่ให้ทั้งคืนเสียเพราะรอบเดียว
            traceback.print_exc()
            row["error"] = f"{type(e).__name__}: {e}"[:200]
            try:
                import torch
                torch.cuda.empty_cache()  # คืนหน่วยความจำ GPU ก่อนรอบถัดไป
            except Exception:
                pass
        append(row)
        summary()

    print("\nเสร็จทุกรอบ ผลอยู่ที่", RESULTS)


if __name__ == "__main__":
    main()
