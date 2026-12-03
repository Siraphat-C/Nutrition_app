import io

from PIL import Image

from meal_images import LONG_SIDE_PX, batches, image_path, signed_url_of, to_jpeg


def test_image_path_is_per_user():
    assert image_path(7, 123) == "7/123.jpg"


def test_to_jpeg_shrinks_and_keeps_aspect():
    big = Image.new("RGB", (4000, 3000), (200, 120, 40))
    out = Image.open(io.BytesIO(to_jpeg(big)))
    assert out.format == "JPEG"
    assert out.size == (LONG_SIDE_PX, 480)


def test_to_jpeg_keeps_small_image_size_and_converts_png():
    small = Image.new("RGBA", (300, 200), (10, 20, 30, 255))
    out = Image.open(io.BytesIO(to_jpeg(small)))
    assert out.size == (300, 200) and out.mode == "RGB"


def test_to_jpeg_applies_exif_rotation():
    img = Image.new("RGB", (400, 200))
    exif = img.getexif()
    exif[0x0112] = 6  # ถ่ายแนวตั้ง ต้องหมุน 90 องศา
    buf = io.BytesIO()
    img.save(buf, format="JPEG", exif=exif)
    out = Image.open(io.BytesIO(to_jpeg(Image.open(io.BytesIO(buf.getvalue())))))
    assert out.size == (200, 400)


def test_signed_url_of_handles_key_names_and_errors():
    assert signed_url_of({"signedURL": "https://a"}) == "https://a"
    assert signed_url_of({"signedUrl": "https://b"}) == "https://b"
    assert signed_url_of({"error": "not found", "signedURL": None}) is None


def test_batches():
    assert batches(["a", "b", "c"], 2) == [["a", "b"], ["c"]]
    assert batches([]) == []
