import numpy as np
from PIL import Image, ImageEnhance, ImageFilter

from image_quality import CONFIDENT_MIN, Quality, assess, laplacian_variance, prediction_status


def textured(size: int = 400, seed: int = 0) -> Image.Image:
    """ภาพจำลองที่มีรายละเอียดเหมือนรูปอาหารคมชัด (สีสุ่มเป็นบล็อกเล็ก ๆ ความสว่างกลาง ๆ)"""
    rng = np.random.default_rng(seed)
    blocks = rng.integers(60, 200, size=(size // 8, size // 8, 3), dtype=np.uint8)
    return Image.fromarray(blocks).resize((size, size), Image.Resampling.NEAREST)


def test_sharp_image_passes():
    q = assess(textured())
    assert q.ok, q


def test_blurry_image_detected():
    q = assess(textured().filter(ImageFilter.GaussianBlur(6)))
    assert q.issues == ["blurry"]


def test_dark_image_detected_without_also_calling_it_blurry():
    q = assess(ImageEnhance.Brightness(textured()).enhance(0.2))
    assert q.issues == ["too_dark"]


def test_overexposed_image_detected():
    q = assess(ImageEnhance.Brightness(textured()).enhance(3.0))
    assert "too_bright" in q.issues and "blurry" not in q.issues


def test_small_image_detected():
    assert "too_small" in assess(textured(120)).issues


def test_laplacian_variance_flat_image_is_zero():
    assert laplacian_variance(np.full((50, 50), 128.0)) == 0.0
    assert laplacian_variance(np.zeros((2, 2))) == 0.0


def test_prediction_status():
    good, bad = Quality(100, 150, 0), Quality(5, 150, 0, ["blurry"])
    assert prediction_status(good, 0.95) == "ok"
    assert prediction_status(good, CONFIDENT_MIN - 0.01) == "uncertain"
    assert prediction_status(bad, 0.99) == "bad_image"     # รูปเสียมาก่อน ถึงจะมั่นใจก็ให้ถ่ายใหม่
