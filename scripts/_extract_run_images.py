#!/usr/bin/env python3
# ABOUTME: Extracts all diagram images from a PaperBanana result JSON in a run directory.
# ABOUTME: Saves each critic iteration and picks the best as final.png.

import base64
import json
import sys
from io import BytesIO
from pathlib import Path

try:
    from PIL import Image

    HAS_PIL = True
except ImportError:
    HAS_PIL = False


def save_image(img_data_b64: str, out_path: Path) -> None:
    """Decode base64 image and save as PNG."""
    img_data = base64.b64decode(img_data_b64)
    if HAS_PIL:
        img = Image.open(BytesIO(img_data))
        img.save(out_path)
        print(f"  Saved {out_path.name} ({img.size[0]}x{img.size[1]})")
    else:
        out_path.write_bytes(img_data)
        print(f"  Saved {out_path.name} (raw bytes, install Pillow for proper PNG conversion)")


def extract(run_dir: Path) -> None:
    result_path = run_dir / "result.json"
    if not result_path.exists():
        print("  No result.json found")
        return

    with open(result_path) as f:
        results = json.load(f)

    if not results:
        print("  Empty results")
        return

    item = results[0]
    iterations_dir = run_dir / "iterations"
    iterations_dir.mkdir(exist_ok=True)

    # Extract each critic round
    for round_idx in range(10):
        key = f"target_diagram_critic_desc{round_idx}_base64_jpg"
        if key in item and item[key] and len(item[key]) > 100:
            save_image(item[key], iterations_dir / f"iter_{round_idx}.png")

    # Extract planner baseline
    planner_key = "target_diagram_desc0_base64_jpg"
    if planner_key in item and item[planner_key] and len(item[planner_key]) > 100:
        save_image(item[planner_key], iterations_dir / "iter_planner.png")

    # Pick best image as final.png (last critic round, or planner fallback)
    best_key = None
    for round_idx in range(9, -1, -1):
        key = f"target_diagram_critic_desc{round_idx}_base64_jpg"
        if key in item and item[key] and len(item[key]) > 100:
            best_key = key
            break
    if not best_key:
        if planner_key in item and item[planner_key] and len(item[planner_key]) > 100:
            best_key = planner_key

    if best_key:
        save_image(item[best_key], run_dir / "final.png")
        print(f"  Final image: final.png (from {best_key})")
    else:
        print("  WARNING: No valid image found in results")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("Usage: _extract_run_images.py <run_dir>")
        sys.exit(1)
    extract(Path(sys.argv[1]))
