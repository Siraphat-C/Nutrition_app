"""
ตรวจคุณภาพรูปก่อนวิเคราะห์ (คำนวณล้วน ไม่แตะฐานข้อมูล ทดสอบได้)

ใช้แค่ Pillow + numpy (มีอยู่แล้ว) ไม่ต้องลงไลบรารีเพิ่ม

เกณฑ์และที่มา
- ความเบลอ: variance of the Laplacian (Pech-Pacheco et al., ICPR 2000, "Diatom autofocusing in
  brightfield microscopy: a comparative study") ภาพคมมีขอบชัด ค่า Laplacian แกว่งมาก (variance สูง)
  ภาพเบลอขอบนุ่ม variance ต่ำ  คิดบนภาพขาวดำที่ย่อด้านยาวเหลือ 512 px ให้ทุกรูปเทียบกันได้
- มืด: ค่าเฉลี่ยความสว่าง (0-255) ของภาพขาวดำ
- สว่างจ้า: สัดส่วนพิกเซลที่ขาวจนเกือบสุด (>= 250) ใช้แทนค่าเฉลี่ย เพราะจานขาวพื้นขาวทำให้ค่าเฉลี่ยสูงได้ทั้งที่รูปปกติ
- ตัวเลขเกณฑ์ทีมตั้งจากการทดลองกับรูปจริง 36 รูปในชุด test ของ thai_food_v4 (3 รูปต่อเมนู) ไม่ใช่ค่ามาตรฐานสากล
  รูปปกติ:        Laplacian var ต่ำสุด 24.6, ความสว่างต่ำสุด 90.9, พิกเซลขาวจ้าสูงสุด 42%
  เบลอ (Gaussian r=2): Laplacian var สูงสุด 20.9  → เกณฑ์ 20
  มืด (ลดแสงเหลือ 25%): ความสว่างกลาง 40.8      → เกณฑ์ 50 (รูปปกติต่ำสุด 90.9)
  สว่างจ้า (เพิ่มแสง 1.8 เท่า): พิกเซลขาวจ้ากลาง 53% → เกณฑ์ 50% (รูปปกติสูงสุด 42%)
"""

from __future__ import annotations

from dataclasses import dataclass, field

import numpy as np
from PIL import Image

ANALYSIS_LONG_SIDE = 512     # ย่อก่อนคำนวณ ให้รูปทุกขนาดเทียบเกณฑ์เดียวกันได้ และเร็ว
BLUR_MIN_VARIANCE = 20.0     # ต่ำกว่านี้ = เบลอ
DARK_MAX_MEAN = 50.0         # ความสว่างเฉลี่ยต่ำกว่านี้ = มืดเกินไป
CLIPPED_LEVEL = 250          # พิกเซลที่สว่างตั้งแต่ค่านี้ = ขาวจ้า
BRIGHT_MAX_CLIPPED = 0.50    # พิกเซลขาวจ้าเกินครึ่งภาพ = สว่างจ้าเกินไป
MIN_SIDE_PX = 160            # ด้านสั้นเล็กกว่านี้ = รูปเล็กเกินไป AI มองไม่เห็นรายละเอียด

ISSUE_TEXT = {
    "blurry": "รูปเบลอ ถือกล้องให้นิ่งแล้วถ่ายใหม่",
    "too_dark": "รูปมืดเกินไป ถ่ายในที่สว่างขึ้น",
    "too_bright": "รูปสว่างจ้าเกินไป เลี่ยงแสงส่องตรงหรือแฟลช",
    "too_small": "รูปเล็กเกินไป ถ่ายให้อาหารเต็มกรอบ",
}


@dataclass
class Quality:
    blur_variance: float
    brightness: float
    clipped: float
    issues: list[str] = field(default_factory=list)

    @property
    def ok(self) -> bool:
        return not self.issues


def _gray_small(image: Image.Image) -> np.ndarray:
    g = image.convert("L")
    w, h = g.size
    scale = ANALYSIS_LONG_SIDE / max(w, h)
    if scale < 1:
        g = g.resize((max(1, round(w * scale)), max(1, round(h * scale))), Image.Resampling.BILINEAR)
    return np.asarray(g, dtype=np.float64)


def laplacian_variance(gray: np.ndarray) -> float:
    """variance ของ Laplacian 4 ทิศ (kernel [[0,1,0],[1,-4,1],[0,1,0]]) ไม่รวมขอบภาพ"""
    if gray.shape[0] < 3 or gray.shape[1] < 3:
        return 0.0
    c = gray[1:-1, 1:-1]
    lap = gray[:-2, 1:-1] + gray[2:, 1:-1] + gray[1:-1, :-2] + gray[1:-1, 2:] - 4 * c
    return float(lap.var())


def assess(image: Image.Image) -> Quality:
    gray = _gray_small(image)
    q = Quality(blur_variance=laplacian_variance(gray), brightness=float(gray.mean()),
                clipped=float((gray >= CLIPPED_LEVEL).mean()))
    if min(image.size) < MIN_SIDE_PX:
        q.issues.append("too_small")
    if q.brightness < DARK_MAX_MEAN:
        q.issues.append("too_dark")
    elif q.clipped > BRIGHT_MAX_CLIPPED:
        q.issues.append("too_bright")
    # รูปมืด/สว่างจ้า ขอบจะจางจนดูเหมือนเบลอ บอกแค่เรื่องแสงพอ ผู้ใช้แก้ทีละอย่าง
    if q.blur_variance < BLUR_MIN_VARIANCE and not ({"too_dark", "too_bright"} & set(q.issues)):
        q.issues.append("blurry")
    return q


# ความมั่นใจของ AI ต่ำกว่านี้ = ไม่ฟันธง ให้ผู้ใช้เลือกจากตัวเลือก (ทีมกำหนด ใช้ค่าเดียวกับที่แอปขึ้นสีส้มอยู่แล้ว)
CONFIDENT_MIN = 0.60
TOP_CANDIDATES = 3


def prediction_status(quality: Quality, confidence: float) -> str:
    """bad_image = รูปมีปัญหา ควรถ่ายใหม่, uncertain = AI ไม่มั่นใจ ให้เลือกเอง, ok = ใช้ผลได้"""
    if not quality.ok:
        return "bad_image"
    if confidence < CONFIDENT_MIN:
        return "uncertain"
    return "ok"
