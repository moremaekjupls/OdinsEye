#!/usr/bin/env python3
"""Иконка приложения Odin's Eye из готовой картинки.

    python3 Scripts/make-icons.py

Берёт Resources/AppIcon-1024.png (робот, утверждён Дамиром 12.12.2026:
его картинка, обрезанная от рамки, плитка 824 со скруглением 185 на
холсте 1024 и мягкой тенью) и пишет Resources/AppIcon.icns через iconutil.
Прежний ворон, нарисованный кодом, заменён.
"""
import pathlib
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = ROOT / "Resources" / "AppIcon-1024.png"
ICNS = ROOT / "Resources" / "AppIcon.icns"


def main() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        iconset = pathlib.Path(tmp) / "AppIcon.iconset"
        iconset.mkdir()
        for size in (16, 32, 128, 256, 512):
            for scale in (1, 2):
                px = size * scale
                name = f"icon_{size}x{size}{'@2x' if scale == 2 else ''}.png"
                subprocess.run(["sips", "-z", str(px), str(px), str(SOURCE), "--out", str(iconset / name)],
                               check=True, stdout=subprocess.DEVNULL)
        subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(ICNS)], check=True)
    print(f"wrote {ICNS.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
