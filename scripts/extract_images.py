#!/usr/bin/env python3
# ABOUTME: Extract final diagram images from PaperBanana result JSON files.
# ABOUTME: Decodes base64 JPEG images and saves them as PNG, picking the best critic round.

import json
import base64
import sys
from pathlib import Path
from PIL import Image
from io import BytesIO


def extract_images(json_path, output_dir):
    """Extract the best diagram image for each item in a PaperBanana result JSON.

    For each item, finds the last successful critic round image. Falls back to
    the planner output if no critic round succeeded.
    """
    output_dir = Path(output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)

    with open(json_path, "r", encoding="utf-8") as f:
        results = json.load(f)

    for item in results:
        filename = item.get("filename", "unknown")

        # Find the best image: last critic round, then planner fallback
        image_b64 = None
        for round_idx in range(3, -1, -1):
            key = f"target_diagram_critic_desc{round_idx}_base64_jpg"
            if key in item and item[key] and len(item[key]) > 100:
                image_b64 = item[key]
                break

        if not image_b64:
            # Fallback to planner output
            key = "target_diagram_desc0_base64_jpg"
            image_b64 = item.get(key)

        if not image_b64 or len(image_b64) < 100:
            print(f"  Skipping {filename}: no valid image")
            continue

        # Decode and save
        img_data = base64.b64decode(image_b64)
        img = Image.open(BytesIO(img_data))
        out_path = output_dir / f"{filename}.png"
        img.save(out_path)
        print(f"  Saved {out_path} ({img.size[0]}x{img.size[1]})")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        print("Usage: extract_images.py <result.json> <output_dir>")
        print()
        print("Extract final diagram PNGs from a PaperBanana result JSON.")
        print("Each item's best image (last critic round or planner fallback)")
        print("is saved as <filename>.png in the output directory.")
        sys.exit(1)

    extract_images(sys.argv[1], sys.argv[2])
