"""รูปอาหารของแต่ละมื้อ: ย่อรูปก่อนเก็บใน Supabase Storage (bucket ส่วนตัว)
แอปเห็นรูปผ่านลิงก์ชั่วคราว (signed URL) ที่ backend สร้างให้เท่านั้น"""
from __future__ import annotations

import io

from PIL import Image, ImageOps

BUCKET = "meal-images"
LONG_SIDE_PX = 640           # ด้านยาวสุดของรูปที่เก็บ (พอสำหรับรูปเล็กในรายการและรูปใหญ่ในหน้ารายละเอียด)
JPEG_QUALITY = 80            # ไฟล์ละประมาณ 50-100 KB
SIGNED_URL_SECONDS = 60 * 60  # ลิงก์รูปใช้ได้ 1 ชั่วโมง
REMOVE_BATCH = 100           # ลบไฟล์ใน Storage ทีละไม่เกิน 100 ไฟล์


def image_path(user_id: int, log_id: int) -> str:
    """ที่อยู่ไฟล์ใน bucket: <user_id>/<log_id>.jpg"""
    return f"{user_id}/{log_id}.jpg"


def to_jpeg(image: Image.Image) -> bytes:
    """หมุนรูปตามข้อมูล EXIF (รูปจากมือถือ) ย่อให้ด้านยาวไม่เกิน LONG_SIDE_PX แล้วแปลงเป็น JPEG"""
    img = ImageOps.exif_transpose(image)
    img = img.convert("RGB")
    img.thumbnail((LONG_SIDE_PX, LONG_SIDE_PX), Image.Resampling.LANCZOS)
    out = io.BytesIO()
    img.save(out, format="JPEG", quality=JPEG_QUALITY, optimize=True)
    return out.getvalue()


def signed_url_of(item: dict) -> str | None:
    """ผลจาก create_signed_urls แต่ละรายการ (ชื่อคีย์ต่างกันตามเวอร์ชันของไลบรารี)"""
    if item.get("error"):
        return None
    return item.get("signedURL") or item.get("signedUrl")


def batches(items: list[str], size: int = REMOVE_BATCH) -> list[list[str]]:
    return [items[i:i + size] for i in range(0, len(items), size)]
