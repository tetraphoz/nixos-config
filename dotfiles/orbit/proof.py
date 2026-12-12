"""Render a private, paged contact sheet without importing a catalog."""

import io
from pathlib import Path
import subprocess

from PIL import Image, ImageDraw, ImageFont, ImageOps

RAW = {".arw", ".dng", ".nef", ".cr2", ".cr3", ".raf"}
PICTURES = RAW | {".jpg", ".jpeg", ".png", ".webp", ".tif", ".tiff"}
PAGE = 16


def frames(folder):
    # One slot per exposure. Prefer a camera JPEG to decoding its companion RAW.
    photos = {}
    for path in sorted(folder.iterdir()):
        ext = path.suffix.lower()
        if (
            path.name.startswith(".")
            or ext not in PICTURES
            or path.is_symlink()
            or not path.is_file()
        ):
            continue
        group = photos.setdefault(path.stem, [])
        group.append(path)
    return [
        (
            min(paths, key=lambda p: p.suffix.lower() in RAW),
            any(p.suffix.lower() in RAW for p in paths),
        )
        for paths in photos.values()
    ]


def thumbnail(path):
    source = path
    if path.suffix.lower() in RAW:
        for tag in ("-PreviewImage", "-JpgFromRaw", "-ThumbnailImage"):
            result = subprocess.run(
                ["exiftool", "-b", tag, str(path.absolute())],
                capture_output=True,
                timeout=6,
            )
            if result.stdout:
                source = io.BytesIO(result.stdout)
                break
        else:
            return None
    with Image.open(source) as image:
        image.thumbnail((364, 212), Image.Resampling.LANCZOS)
        return ImageOps.exif_transpose(image).convert("RGB")


def sheet(folder, photos, page, output, font_dir):
    start = (page - 1) * PAGE
    if not 0 <= start < len(photos):
        raise ValueError("No frames on this page")
    board = Image.new("RGB", (1600, 1184), "#17131b")
    draw = ImageDraw.Draw(board)
    title = ImageFont.truetype(str(font_dir / "IBMPlexSans-SemiBold.otf"), 30)
    mono = ImageFont.truetype(str(font_dir / "IBMPlexMono-Regular.otf"), 17)
    hot, paper = "#ffad76", "#ffefe0"
    draw.text((32, 17), "ORBIT    /    CONTACTS", font=title, fill=hot)
    draw.text((440, 24), folder.name[:56], font=mono, fill=paper)
    pages = (len(photos) + PAGE - 1) // PAGE
    draw.text(
        (1564, 24),
        f"{len(photos)} FRAMES     {page:02} / {pages:02}",
        font=mono,
        fill=hot,
        anchor="ra",
    )
    for index, (path, raw) in enumerate(photos[start : start + PAGE]):
        x, y = 32 + index % 4 * 388, 84 + index // 4 * 270
        draw.rectangle((x, y, x + 371, y + 220), fill="#0c0a0e")
        try:
            image = thumbnail(path)
        except (
            OSError,
            ValueError,
            Image.DecompressionBombError,
            subprocess.TimeoutExpired,
        ):
            image = None
        if image is None:
            draw.text(
                (x + 186, y + 110), "NO PREVIEW", font=mono, fill="#c5b2bd", anchor="mm"
            )
        else:
            board.paste(
                image, (x + (372 - image.width) // 2, y + (220 - image.height) // 2)
            )
        draw.text((x, y + 229), f"{start + index + 1:03}", font=mono, fill=hot)
        draw.text((x + 54, y + 229), path.stem[:23], font=mono, fill=paper)
        if raw:
            draw.text((x + 370, y + 229), "RAW", font=mono, fill=hot, anchor="ra")
    # No source EXIF/GPS is copied. Refuse to overwrite another sheet.
    with Path(output).open("xb") as file:
        board.save(file, format="JPEG", quality=92, subsampling=0)
