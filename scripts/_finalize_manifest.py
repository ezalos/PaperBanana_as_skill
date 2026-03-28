#!/usr/bin/env python3
# ABOUTME: Updates run.json manifest with final outputs after a PaperBanana run.
# ABOUTME: Called by run.sh after image extraction to record duration, exit code, and output paths.

import argparse
import json
from pathlib import Path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--run-dir", required=True)
    parser.add_argument("--duration", type=int, required=True)
    parser.add_argument("--exit-code", type=int, required=True)
    parser.add_argument("--deployed-to", default="")
    args = parser.parse_args()

    run_dir = Path(args.run_dir)
    manifest_path = run_dir / "run.json"

    with open(manifest_path) as f:
        manifest = json.load(f)

    # Collect iteration images
    iterations_dir = run_dir / "iterations"
    iterations = []
    if iterations_dir.exists():
        iterations = sorted(
            [
                f"iterations/{p.name}"
                for p in iterations_dir.glob("iter_*.png")
                if p.name != "iter_planner.png"
            ]
        )

    manifest["duration_seconds"] = args.duration
    manifest["exit_code"] = args.exit_code
    manifest["outputs"] = {
        "result_json": "result.json" if (run_dir / "result.json").exists() else None,
        "final_image": "final.png" if (run_dir / "final.png").exists() else None,
        "iterations": iterations,
        "deployed_to": args.deployed_to or None,
    }

    with open(manifest_path, "w") as f:
        json.dump(manifest, f, indent=2, ensure_ascii=False)


if __name__ == "__main__":
    main()
