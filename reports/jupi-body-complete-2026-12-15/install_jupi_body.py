"""Installs Jupi look 2 (thunder drummer; CODEX-ART-99b, -100, -100a-fix, -100b-fix)
body art candidates into smash-nine-prototype/assets/art/jupi/.

NOTE: This script is prepared by Session ② (Art & Visuals) for Session ① (Lead / Integration)
to run when wiring Jupi into main (after user approval of the 10/10 body rows).

Files produced under smash-nine-prototype/assets/art/jupi/:
  jupi_sheet.png         idle 6 | walk 8 (two rows) | jump 1 | fall 1 | attack 6 | shield 6 | hurt 1
  jupi_jump.png          3 frames (128px)
  jupi_fall.png          2 frames (128px)
  jupi_hurt.png          3 frames (128px)
  jupi_land.png          2 frames (128px)
  jupi_victory.png       6 frames (192px)
  jupi_defeat.png        6 frames (192px)
  jupi_illustration.png  1024x1536 (import as lossy WebP q0.9, size_limit=768 per D52/D55)
  jupi_face.png          256x256 (import as lossy WebP q0.9 per D52)

Usage (from repo root):
  python reports/jupi-body-complete-2026-12-15/install_jupi_body.py [--jump-frame 2] [--fall-frame 1] [--hurt-frame 1]
"""
import argparse
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
BAKE = ROOT / "art" / "bakeoff" / "jupi"
CONCEPT = ROOT / "art" / "bakeoff" / "newchar-2026-11-26" / "jupi" / "2"
DST = ROOT / "smash-nine-prototype" / "assets" / "art" / "jupi"
CELL = 128


def single(strip_path: Path, number: int, out: Path) -> Path:
    image = Image.open(strip_path).convert("RGBA")
    index = number - 1
    if (index + 1) * CELL > image.width:
        raise SystemExit(f"{strip_path.name} has no frame {number}")
    image.crop((index * CELL, 0, (index + 1) * CELL, CELL)).save(out)
    return out


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--jump-frame", type=int, default=2)
    parser.add_argument("--fall-frame", type=int, default=1)
    parser.add_argument("--hurt-frame", type=int, default=1)
    args = parser.parse_args()

    DST.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        rows = [
            BAKE / "jupi-idle-v1.png",
            BAKE / "jupi-walk-v1.png",
            single(BAKE / "jupi-jump-v1.png", args.jump_frame, tmp_dir / "jump1.png"),
            single(BAKE / "jupi-fall-v1.png", args.fall_frame, tmp_dir / "fall1.png"),
            BAKE / "jupi-attack-v1.png",
            BAKE / "jupi-shield-v1.png",
            single(BAKE / "jupi-hurt-v1.png", args.hurt_frame, tmp_dir / "hurt1.png"),
        ]
        subprocess.run(
            [
                sys.executable,
                str(ROOT / "tools" / "sprite_pipeline" / "assemble.py"),
                "--cell",
                str(CELL),
                "--out",
                str(DST / "jupi_sheet.png"),
            ]
            + [str(row) for row in rows],
            check=True,
        )

    copies = [
        (BAKE / "jupi-jump-v1.png", DST / "jupi_jump.png"),
        (BAKE / "jupi-fall-v1.png", DST / "jupi_fall.png"),
        (BAKE / "jupi-hurt-v1.png", DST / "jupi_hurt.png"),
        (BAKE / "jupi-land-v1.png", DST / "jupi_land.png"),
        (BAKE / "jupi-victory-v1.png", DST / "jupi_victory.png"),
        (BAKE / "jupi-defeat-v1.png", DST / "jupi_defeat.png"),
        (CONCEPT / "jupi_illustration-2.png", DST / "jupi_illustration.png"),
        (CONCEPT / "jupi_face-2.png", DST / "jupi_face.png"),
    ]
    for src, dst in copies:
        if not src.exists():
            raise SystemExit(f"Missing source: {src}")
        shutil.copyfile(src, dst)

    sheet = Image.open(DST / "jupi_sheet.png")
    print(f"Installed jupi_sheet.png {sheet.size} + {len(copies)} files into {DST.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
