#!/usr/bin/env python3
from pathlib import Path
import shutil
import subprocess
import struct

from PIL import Image


ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / "Resources" / "AppIconSource.png"
ICONSET = ROOT / ".tmp" / "AppIcon.iconset"
OUTPUT = ROOT / "Resources" / "AppIcon.icns"

SIZES = [
    (16, "icon_16x16.png", "icp4"),
    (32, "icon_16x16@2x.png", "icp5"),
    (32, "icon_32x32.png", None),
    (64, "icon_32x32@2x.png", "icp6"),
    (128, "icon_128x128.png", "ic07"),
    (256, "icon_128x128@2x.png", None),
    (256, "icon_256x256.png", "ic08"),
    (512, "icon_256x256@2x.png", None),
    (512, "icon_512x512.png", "ic09"),
    (1024, "icon_512x512@2x.png", "ic10"),
]


def main() -> None:
    if not SOURCE.is_file():
        raise SystemExit(f"missing icon source: {SOURCE}")

    shutil.rmtree(ICONSET, ignore_errors=True)
    ICONSET.mkdir(parents=True, exist_ok=True)

    source = Image.open(SOURCE).convert("RGBA")
    for size, name, _ in SIZES:
        resized = source.resize((size, size), Image.Resampling.LANCZOS)
        resized.save(ICONSET / name, "PNG")

    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    try:
        subprocess.run(["iconutil", "-c", "icns", str(ICONSET), "-o", str(OUTPUT)], check=True)
    except subprocess.CalledProcessError:
        write_png_backed_icns()
    print(f"Wrote {OUTPUT}")


def write_png_backed_icns() -> None:
    chunks = []
    for _, name, chunk_type in SIZES:
        if chunk_type is None:
            continue
        png = (ICONSET / name).read_bytes()
        chunk = chunk_type.encode("ascii") + struct.pack(">I", len(png) + 8) + png
        chunks.append(chunk)

    body = b"".join(chunks)
    OUTPUT.write_bytes(b"icns" + struct.pack(">I", len(body) + 8) + body)


if __name__ == "__main__":
    main()
