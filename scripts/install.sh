#!/usr/bin/env bash
# ABOUTME: Automated installer for the Official PaperBanana (dwzhu-pku).
# ABOUTME: Clones the repo, sets up Python venv, installs deps, applies patches, configures models.

set -euo pipefail

# --- Paths ---
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACKAGE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_ROOT="$(cd "$PACKAGE_DIR/.." && pwd)"

# Override with PAPERBANANA_DIR env var, default to inside paperbanana/
PAPERBANANA_DIR="${PAPERBANANA_DIR:-$PACKAGE_DIR/PaperBanana}"
PAPERBANANA_DIR="$(cd "$(dirname "$PAPERBANANA_DIR")" 2>/dev/null && pwd)/$(basename "$PAPERBANANA_DIR")" || true

echo "=== PaperBanana Installer ==="
echo "Target directory: $PAPERBANANA_DIR"
echo ""

# --- Prerequisites ---
missing=()

if ! command -v git &>/dev/null; then
    missing+=("git")
fi

if ! command -v uv &>/dev/null; then
    missing+=("uv (https://docs.astral.sh/uv/)")
fi

# Check for Python 3.12
python_cmd=""
if command -v python3.12 &>/dev/null; then
    python_cmd="python3.12"
elif command -v python3 &>/dev/null; then
    py_version="$(python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')"
    if [[ "$py_version" == "3.12" ]]; then
        python_cmd="python3"
    fi
fi
if [[ -z "$python_cmd" ]]; then
    missing+=("python3.12")
fi

if [[ ${#missing[@]} -gt 0 ]]; then
    echo "ERROR: Missing prerequisites:"
    for dep in "${missing[@]}"; do
        echo "  - $dep"
    done
    exit 1
fi

echo "[1/7] Prerequisites OK ($python_cmd, uv, git)"

# --- Clone ---
if [[ -d "$PAPERBANANA_DIR/.git" ]]; then
    echo "[2/7] Repository already cloned at $PAPERBANANA_DIR — skipping"
else
    echo "[2/7] Cloning dwzhu-pku/PaperBanana..."
    git clone https://github.com/dwzhu-pku/PaperBanana.git "$PAPERBANANA_DIR"
fi

cd "$PAPERBANANA_DIR"

# --- Venv ---
if [[ -d ".venv" ]]; then
    echo "[3/7] Virtual environment already exists — skipping"
else
    echo "[3/7] Creating Python 3.12 virtual environment..."
    uv venv --python 3.12
fi

# --- Dependencies ---
echo "[4/7] Installing dependencies..."
# shellcheck disable=SC1091
source .venv/bin/activate
uv pip install -r requirements.txt

# --- Patch ---
PATCH_FILE="$PACKAGE_DIR/patches/planner_agent.patch"
if [[ ! -f "$PATCH_FILE" ]]; then
    echo "[5/7] WARNING: Patch file not found at $PATCH_FILE — skipping"
elif git apply --check "$PATCH_FILE" 2>/dev/null; then
    echo "[5/7] Applying planner_agent.py patch..."
    git apply "$PATCH_FILE"
else
    echo "[5/7] Patch already applied or does not apply cleanly — skipping"
fi

# --- Model config ---
if [[ -f "configs/model_config.yaml" ]]; then
    echo "[6/7] configs/model_config.yaml already exists — skipping"
else
    echo "[6/7] Creating configs/model_config.yaml..."
    mkdir -p configs
    cat > configs/model_config.yaml << 'YAML'
defaults:
  model_name: "gemini-2.0-flash"
  image_model_name: "gemini-3-pro-image-preview"

api_keys:
  google_api_key: ""   # loaded from GOOGLE_API_KEY env var
  openai_api_key: ""
  anthropic_api_key: ""
YAML
fi

# --- Demo data directory ---
mkdir -p data/Demo/diagram

# --- .envrc ---
if [[ -f ".envrc" ]]; then
    echo "[7/7] .envrc already exists — skipping"
else
    echo "[7/7] Copying .envrc.template..."
    cp "$PACKAGE_DIR/.envrc.template" .envrc
    echo "     >>> IMPORTANT: Edit .envrc and fill in your GEMINI_API_KEY, then run: direnv allow"
fi

echo ""
echo "=== Installation complete ==="
echo ""
echo "PaperBanana installed at: $PAPERBANANA_DIR"
echo ""
echo "Next steps:"
echo "  1. cd $PAPERBANANA_DIR"
echo "  2. Edit .envrc with your Gemini API key"
echo "  3. Run: direnv allow"
echo "  4. source .venv/bin/activate"
echo "  5. See README.md in the paperbanana/ package for usage instructions"
