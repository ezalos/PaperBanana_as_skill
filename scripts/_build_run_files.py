#!/usr/bin/env python3
# ABOUTME: Builds input.json and initial run.json for a PaperBanana run.
# ABOUTME: Called by run.sh to avoid shell quoting issues with large text content.

import argparse
import json
from datetime import datetime
from pathlib import Path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--run-dir", required=True)
    parser.add_argument("--filename", required=True)
    parser.add_argument("--caption", required=True)
    parser.add_argument("--max-critic-rounds", type=int, required=True)
    parser.add_argument("--retrieval-setting", required=True)
    parser.add_argument("--exp-mode", required=True)
    parser.add_argument("--model-name", required=True)
    parser.add_argument("--image-model-name", required=True)
    parser.add_argument("--run-id", required=True)
    parser.add_argument("--word-count", type=int, required=True)
    parser.add_argument("--from-run", default=None)
    args = parser.parse_args()

    run_dir = Path(args.run_dir)
    content = (run_dir / "input.txt").read_text()

    # Build PaperBanana input JSON
    input_data = [
        {
            "filename": args.filename,
            "caption": f"Figure 1: {args.caption}",
            "content": content,
            "visual_intent": args.caption,
            "max_critic_rounds": args.max_critic_rounds,
        }
    ]
    with open(run_dir / "input.json", "w") as f:
        json.dump(input_data, f, indent=2, ensure_ascii=False)

    # Build initial manifest
    manifest = {
        "run_id": args.run_id,
        "timestamp": datetime.now().isoformat(),
        "duration_seconds": None,
        "inputs": {
            "content_file": "input.txt",
            "caption": args.caption,
            "filename": args.filename,
            "content_words": args.word_count,
        },
        "flags": {
            "max_critic_rounds": args.max_critic_rounds,
            "retrieval_setting": args.retrieval_setting,
            "exp_mode": args.exp_mode,
            "model_name": args.model_name,
            "image_model_name": args.image_model_name,
        },
        "outputs": None,
        "exit_code": None,
    }
    if args.from_run:
        manifest["from_run"] = args.from_run

    with open(run_dir / "run.json", "w") as f:
        json.dump(manifest, f, indent=2, ensure_ascii=False)


if __name__ == "__main__":
    main()
