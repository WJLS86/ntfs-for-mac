#!/usr/bin/env python3
from pathlib import Path
import shutil
import subprocess

import numpy as np
from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "Assets" / "MacNTFSIconBase.png"
LEGACY_SOURCE = ROOT / "icon_1024.png"
OUTPUT_1024 = ROOT / "icon_1024.png"
ICONSET = ROOT / "AppIcon.iconset"
ICNS = ROOT / "MacNTFS.icns"


def ensure_source() -> None:
    SOURCE.parent.mkdir(parents=True, exist_ok=True)
    if not SOURCE.exists():
        shutil.copyfile(LEGACY_SOURCE, SOURCE)


def superellipse_mask(size: int, exponent: float = 4.7) -> Image.Image:
    coords = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    x, y = np.meshgrid(coords, coords)
    distance = np.power(np.abs(x), exponent) + np.power(np.abs(y), exponent)
    coverage = np.clip((1.0 - distance) * 16.0, 0.0, 1.0)
    return Image.fromarray((coverage * 255).astype(np.uint8), "L")


def rounded_icon(source: Image.Image, size: int) -> Image.Image:
    image = source.convert("RGBA").resize((size, size), Image.Resampling.LANCZOS)
    image.putalpha(superellipse_mask(size))
    return image


def write_iconset(source: Image.Image) -> None:
    if ICONSET.exists():
        shutil.rmtree(ICONSET)
    ICONSET.mkdir(parents=True)

    sizes = [
        (16, "icon_16x16.png"),
        (32, "icon_16x16@2x.png"),
        (32, "icon_32x32.png"),
        (64, "icon_32x32@2x.png"),
        (128, "icon_128x128.png"),
        (256, "icon_128x128@2x.png"),
        (256, "icon_256x256.png"),
        (512, "icon_256x256@2x.png"),
        (512, "icon_512x512.png"),
        (1024, "icon_512x512@2x.png"),
    ]

    for pixel_size, filename in sizes:
        rounded_icon(source, pixel_size).save(ICONSET / filename)


def main() -> None:
    ensure_source()
    source = Image.open(SOURCE)
    rounded_icon(source, 1024).save(OUTPUT_1024)
    write_iconset(source)
    subprocess.run(["iconutil", "-c", "icns", str(ICONSET), "-o", str(ICNS)], check=True)


if __name__ == "__main__":
    main()
