#!/usr/bin/env bash
# ABOUTME: Full lifecycle wrapper for PaperBanana diagram generation.
# ABOUTME: Archives inputs, runs generation, extracts images, and builds a run manifest.

set -euo pipefail

# --- Paths ---
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACKAGE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PAPERBANANA_DIR="${PAPERBANANA_DIR:-$PACKAGE_DIR/PaperBanana}"
RUNS_DIR="$PACKAGE_DIR/runs"

# --- Defaults ---
CONTENT=""
CONTENT_FILE=""
CAPTION=""
FILENAME="diagram"
MAX_CRITIC_ROUNDS=3
RETRIEVAL_SETTING="none"
EXP_MODE="demo_planner_critic"
MODEL_NAME="gemini-2.0-flash"
IMAGE_MODEL_NAME="gemini-3-pro-image-preview"
DEST=""
FROM_RUN=""

# --- Usage ---
usage() {
    cat <<'EOF'
Usage: run.sh [OPTIONS]

Generate a PaperBanana diagram with full input/output archiving.

OPTIONS:
  --content TEXT        Methodology text (300+ words). Mutually exclusive with --content-file.
  --content-file PATH   Path to a text file with methodology content.
  --caption TEXT        Communicative intent caption (REQUIRED).
  --filename NAME      Output filename stem (default: diagram).
  --iterations N       Max critic rounds (default: 3).
  --model NAME         VLM model (default: gemini-2.0-flash).
  --image-model NAME   Image model (default: gemini-3-pro-image-preview).
  --dest DIR           Copy final image to this directory as <filename>_<run_id>.png.
  --from-run RUN_ID    Reuse inputs/flags from a previous run. Override with other flags.
  -h, --help           Show this help.

EXAMPLES:
  # Fresh run
  run.sh --content-file /tmp/rag-desc.txt \
         --caption "Illustrate the three-step RAG pipeline" \
         --filename rag-pipeline \
         --iterations 3 \
         --dest slides/session-03/assets/infographics/

  # Retry with different caption
  run.sh --from-run run_20260328_143000_abc123 \
         --caption "New caption here"
EOF
    exit 0
}

# Track which flags were explicitly set on CLI
declare -A EXPLICIT_FLAGS

# --- Parse args ---
while [[ $# -gt 0 ]]; do
    case "$1" in
        --content)       CONTENT="$2"; EXPLICIT_FLAGS[content]=1; shift 2 ;;
        --content-file)  CONTENT_FILE="$2"; EXPLICIT_FLAGS[content_file]=1; shift 2 ;;
        --caption)       CAPTION="$2"; EXPLICIT_FLAGS[caption]=1; shift 2 ;;
        --filename)      FILENAME="$2"; EXPLICIT_FLAGS[filename]=1; shift 2 ;;
        --iterations)    MAX_CRITIC_ROUNDS="$2"; EXPLICIT_FLAGS[iterations]=1; shift 2 ;;
        --model)         MODEL_NAME="$2"; EXPLICIT_FLAGS[model]=1; shift 2 ;;
        --image-model)   IMAGE_MODEL_NAME="$2"; EXPLICIT_FLAGS[image_model]=1; shift 2 ;;
        --dest)          DEST="$2"; EXPLICIT_FLAGS[dest]=1; shift 2 ;;
        --from-run)      FROM_RUN="$2"; shift 2 ;;
        -h|--help)       usage ;;
        *) echo "ERROR: Unknown option: $1"; exit 1 ;;
    esac
done

# --- Load from previous run (if --from-run) ---
if [[ -n "$FROM_RUN" ]]; then
    PREV_DIR="$RUNS_DIR/$FROM_RUN"
    PREV_MANIFEST="$PREV_DIR/run.json"
    if [[ ! -f "$PREV_MANIFEST" ]]; then
        echo "ERROR: Previous run manifest not found: $PREV_MANIFEST"
        exit 1
    fi

    echo "Loading defaults from previous run: $FROM_RUN"

    # Only override values that were NOT explicitly set on CLI
    if [[ -z "${EXPLICIT_FLAGS[caption]:-}" ]]; then
        CAPTION="$(python3 -c "import json; print(json.load(open('$PREV_MANIFEST'))['inputs']['caption'])")"
    fi
    if [[ -z "${EXPLICIT_FLAGS[filename]:-}" ]]; then
        FILENAME="$(python3 -c "import json; print(json.load(open('$PREV_MANIFEST'))['inputs']['filename'])")"
    fi
    if [[ -z "${EXPLICIT_FLAGS[iterations]:-}" ]]; then
        MAX_CRITIC_ROUNDS="$(python3 -c "import json; print(json.load(open('$PREV_MANIFEST'))['flags']['max_critic_rounds'])")"
    fi
    if [[ -z "${EXPLICIT_FLAGS[model]:-}" ]]; then
        MODEL_NAME="$(python3 -c "import json; print(json.load(open('$PREV_MANIFEST'))['flags']['model_name'])")"
    fi
    if [[ -z "${EXPLICIT_FLAGS[image_model]:-}" ]]; then
        IMAGE_MODEL_NAME="$(python3 -c "import json; print(json.load(open('$PREV_MANIFEST'))['flags']['image_model_name'])")"
    fi
    # Reuse previous content if no new content provided
    if [[ -z "${EXPLICIT_FLAGS[content]:-}" && -z "${EXPLICIT_FLAGS[content_file]:-}" ]]; then
        CONTENT_FILE="$PREV_DIR/input.txt"
    fi
fi

# --- Resolve content ---
if [[ -n "$CONTENT_FILE" && -n "$CONTENT" ]]; then
    echo "ERROR: --content and --content-file are mutually exclusive"
    exit 1
fi

if [[ -n "$CONTENT_FILE" ]]; then
    if [[ ! -f "$CONTENT_FILE" ]]; then
        echo "ERROR: Content file not found: $CONTENT_FILE"
        exit 1
    fi
    CONTENT="$(cat "$CONTENT_FILE")"
fi

# --- Validate ---
if [[ -z "$CONTENT" ]]; then
    echo "ERROR: --content or --content-file is required"
    exit 1
fi

if [[ -z "$CAPTION" ]]; then
    echo "ERROR: --caption is required"
    exit 1
fi

if [[ ! -d "$PAPERBANANA_DIR/.venv" ]]; then
    echo "ERROR: PaperBanana not installed at $PAPERBANANA_DIR"
    echo "Run: paperbanana/scripts/install.sh"
    exit 1
fi

if [[ -z "${GOOGLE_API_KEY:-}" ]]; then
    echo "ERROR: GOOGLE_API_KEY is not set. Run: source .envrc"
    exit 1
fi

WORD_COUNT=$(echo "$CONTENT" | wc -w | tr -d ' ')
if [[ "$WORD_COUNT" -lt 50 ]]; then
    echo "ERROR: Content is only $WORD_COUNT words. Minimum 200 recommended, 300+ for best results."
    exit 1
fi

if [[ "$WORD_COUNT" -lt 200 ]]; then
    echo "WARNING: Content is $WORD_COUNT words. 300+ recommended for best results."
fi

# --- Generate run ID ---
RUN_ID="run_$(date +%Y%m%d_%H%M%S)_$(head -c 3 /dev/urandom | xxd -p)"
RUN_DIR="$RUNS_DIR/$RUN_ID"
mkdir -p "$RUN_DIR/iterations"

echo ""
echo "=== PaperBanana Run: $RUN_ID ==="
echo "Filename:   $FILENAME"
echo "Caption:    $CAPTION"
echo "Content:    $WORD_COUNT words"
echo "Iterations: $MAX_CRITIC_ROUNDS"
echo "Models:     $MODEL_NAME / $IMAGE_MODEL_NAME"
echo "Run dir:    $RUN_DIR"
[[ -n "$DEST" ]] && echo "Dest:       $DEST"
echo ""

# --- Archive inputs ---
# Write content to file (all data flows through files, not shell vars, to avoid quoting issues)
echo "$CONTENT" > "$RUN_DIR/input.txt"

# Build input.json and initial run.json via Python (avoids shell quoting nightmares)
python3 "$SCRIPT_DIR/_build_run_files.py" \
    --run-dir "$RUN_DIR" \
    --filename "$FILENAME" \
    --caption "$CAPTION" \
    --max-critic-rounds "$MAX_CRITIC_ROUNDS" \
    --retrieval-setting "$RETRIEVAL_SETTING" \
    --exp-mode "$EXP_MODE" \
    --model-name "$MODEL_NAME" \
    --image-model-name "$IMAGE_MODEL_NAME" \
    --run-id "$RUN_ID" \
    --word-count "$WORD_COUNT" \
    ${FROM_RUN:+--from-run "$FROM_RUN"}

echo "[1/5] Inputs archived"

# --- Place input and run PaperBanana ---
SPLIT_NAME="${RUN_ID}"
INPUT_DEST="$PAPERBANANA_DIR/data/Demo/diagram/${SPLIT_NAME}.json"
mkdir -p "$PAPERBANANA_DIR/data/Demo/diagram"
cp "$RUN_DIR/input.json" "$INPUT_DEST"

echo "[2/5] Running PaperBanana..."
START_EPOCH="$(date +%s)"

# shellcheck disable=SC1091
(
    cd "$PAPERBANANA_DIR"
    source .venv/bin/activate
    python main.py \
        --dataset_name Demo \
        --task_name diagram \
        --split_name "$SPLIT_NAME" \
        --exp_mode "$EXP_MODE" \
        --retrieval_setting "$RETRIEVAL_SETTING" \
        --max_critic_rounds "$MAX_CRITIC_ROUNDS" \
        --model_name "$MODEL_NAME" \
        --image_model_name "$IMAGE_MODEL_NAME"
) || true
PB_EXIT=${PIPESTATUS[0]:-$?}
END_EPOCH="$(date +%s)"
DURATION=$((END_EPOCH - START_EPOCH))

echo "[3/5] PaperBanana finished (exit $PB_EXIT, ${DURATION}s)"

# --- Find result JSON ---
RESULT_JSON=""
if [[ -d "$PAPERBANANA_DIR/results/Demo_diagram" ]]; then
    RESULT_JSON="$(find "$PAPERBANANA_DIR/results/Demo_diagram/" -name "*${SPLIT_NAME}*" -type f 2>/dev/null | sort | tail -1 || true)"
fi

# --- Extract images ---
if [[ -n "$RESULT_JSON" && -f "$RESULT_JSON" ]]; then
    echo "[4/5] Extracting images..."
    cp "$RESULT_JSON" "$RUN_DIR/result.json"
    python3 "$SCRIPT_DIR/_extract_run_images.py" "$RUN_DIR"
else
    echo "[4/5] No result JSON found — skipping extraction"
fi

# --- Copy to destination ---
DEPLOYED_TO=""
if [[ -n "$DEST" && -f "$RUN_DIR/final.png" ]]; then
    mkdir -p "$DEST"
    DEST_NAME="${FILENAME}_${RUN_ID}.png"
    cp "$RUN_DIR/final.png" "$DEST/$DEST_NAME"
    DEPLOYED_TO="$DEST/$DEST_NAME"
    echo "[5/5] Deployed to: $DEPLOYED_TO"
else
    echo "[5/5] No deployment (dest=${DEST:-none}, image=$([ -f "$RUN_DIR/final.png" ] && echo "ok" || echo "none"))"
fi

# --- Update manifest with outputs ---
python3 "$SCRIPT_DIR/_finalize_manifest.py" \
    --run-dir "$RUN_DIR" \
    --duration "$DURATION" \
    --exit-code "$PB_EXIT" \
    --deployed-to "${DEPLOYED_TO}"

echo ""
echo "=== Run complete: $RUN_ID ==="
echo "Run directory: $RUN_DIR"
[[ -f "$RUN_DIR/final.png" ]] && echo "Final image:   $RUN_DIR/final.png"
[[ -n "$DEPLOYED_TO" ]] && echo "Deployed to:   $DEPLOYED_TO"
echo "Manifest:      $RUN_DIR/run.json"
