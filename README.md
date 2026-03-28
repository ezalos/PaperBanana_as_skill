<!-- ABOUTME: Portable setup guide for the Official PaperBanana (dwzhu-pku) academic diagram generator. -->
<!-- ABOUTME: Covers installation, configuration, generation via run.sh wrapper, run archiving, and gotchas. -->

# PaperBanana — Academic Diagram Generator

[PaperBanana](https://github.com/dwzhu-pku/PaperBanana) is a multi-agent academic diagram generation tool by Dawei Zhu et al. (Google Research). It uses Gemini models to convert methodology text into publication-quality diagrams through a pipeline of specialized AI agents: Retriever → Planner → Stylist → Visualizer ↔ Critic. Licensed under Apache-2.0. [Paper](https://huggingface.co/papers/2601.23265).

This directory is self-contained: it includes an automated installer (clones the repo here), a wrapper script that archives every run's inputs and outputs, patches for known bugs, a Claude Code skill, and this guide.

---

## Quick Start

```bash
# 1. Install PaperBanana (clones to paperbanana/PaperBanana/)
./scripts/install.sh

# 2. Set your API key
cd PaperBanana
echo 'export GEMINI_API_KEY="AIzaSy..."' > .envrc
echo 'export GOOGLE_API_KEY="$GEMINI_API_KEY"' >> .envrc
direnv allow  # or: source .envrc
cd ..

# 3. Write your content (300+ words) to a file
cat > /tmp/my-method.txt << 'EOF'
Context:
This diagram illustrates the RAG pipeline for business students...

Elements to represent:
1. User Query — the starting point
2. Retriever — searches a vector database
...
EOF

# 4. Generate with full archiving
source PaperBanana/.envrc  # or let direnv handle it
./scripts/run.sh \
  --content-file /tmp/my-method.txt \
  --caption "Illustrate the three-step RAG pipeline showing query flow through retrieval, augmentation, and generation" \
  --filename rag-pipeline \
  --iterations 3 \
  --dest ../slides/session-03/assets/infographics/

# 5. Check your run
cat runs/run_*/run.json | python3 -m json.tool
```

---

## Prerequisites

- **Python 3.12** — required by PaperBanana's dependencies
- **[uv](https://docs.astral.sh/uv/)** — for venv creation and pip installs
- **git** — to clone the repository
- **[direnv](https://direnv.net/)** (optional) — for automatic `.envrc` loading
- **Gemini API key** — get one at [Google AI Studio](https://aistudio.google.com/)

---

## Installation

### Automated (recommended)

```bash
./scripts/install.sh
```

The script clones PaperBanana into `paperbanana/PaperBanana/`, creates a Python 3.12 venv, installs dependencies, applies the planner crash fix patch, creates `configs/model_config.yaml` with correct defaults, and sets up a `.envrc` template.

Override the install location:

```bash
PAPERBANANA_DIR=/opt/paperbanana ./scripts/install.sh
```

### Manual

```bash
# 1. Clone (inside this directory)
git clone https://github.com/dwzhu-pku/PaperBanana.git PaperBanana
cd PaperBanana

# 2. Create venv & install
uv venv --python 3.12
source .venv/bin/activate
uv pip install -r requirements.txt

# 3. Apply planner crash fix
git apply ../patches/planner_agent.patch

# 4. Create model config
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

# 5. Set up API key
cp ../.envrc.template .envrc
# Edit .envrc with your key, then: direnv allow
```

---

## Generating Diagrams

### Using `run.sh` (recommended)

The wrapper script handles the full lifecycle: validates inputs, archives everything, runs PaperBanana, extracts images, and optionally copies the result to your slides.

```bash
./scripts/run.sh \
  --content-file /tmp/my-method.txt \
  --caption "Illustrate the three-step RAG pipeline..." \
  --filename rag-pipeline \
  --iterations 3 \
  --dest ../slides/session-03/assets/infographics/
```

#### CLI Flags

| Flag | Default | Description |
|------|---------|-------------|
| `--content TEXT` | | Inline content (mutually exclusive with --content-file) |
| `--content-file PATH` | | Path to content file |
| `--caption TEXT` | | Communicative intent caption (REQUIRED) |
| `--filename NAME` | `diagram` | Output filename stem |
| `--iterations N` | `3` | Max critic rounds |
| `--model NAME` | `gemini-2.0-flash` | VLM model |
| `--image-model NAME` | `gemini-3-pro-image-preview` | Image generation model |
| `--dest DIR` | | Auto-copy final image as `<filename>_<run_id>.png` |
| `--from-run RUN_ID` | | Reuse inputs/flags from a previous run |

### Writing Good Content (300+ words)

Structure your content with: Context, Elements (4-5+), Hierarchy, Flow, Annotations. See `skill/SKILL.md` for the full template.

**Tips**: Strip code blocks (they confuse the Planner). More detail = better output. Under 200 words = poor results.

### Writing Good Captions

The caption is a **communicative intent**, not a title.

**Formula**: `"[Action verb] [what] by [how] to [goal]"`

| Quality | Example |
|---------|---------|
| Bad | "RAG architecture" |
| Good | "Illustrate the three-step RAG pipeline showing how user queries flow through retrieval, augmentation, and generation" |

---

## Reviewing & Retrying Runs

Every run is archived in `runs/<run_id>/` with full provenance:

```
runs/run_20260328_143000_abc123/
├── run.json          # Manifest: inputs, flags, timestamps, outputs
├── input.txt         # Raw content (human-readable)
├── input.json        # Exact JSON fed to main.py
├── result.json       # Raw PaperBanana output (base64 images)
├── final.png         # Best extracted image
└── iterations/       # All critic round images
    ├── iter_planner.png
    ├── iter_0.png
    ├── iter_1.png
    └── iter_2.png
```

### Browsing Runs

```bash
# List recent runs
ls -t runs/ | head -10

# Read a run's manifest
cat runs/<run_id>/run.json

# View the input that was used
cat runs/<run_id>/input.txt
```

### Retrying with Changes

`--from-run` loads all inputs/flags from a previous run. Override only what you want to change:

```bash
# Retry with a different caption
./scripts/run.sh --from-run run_20260328_143000_abc123 \
  --caption "New caption here"

# Retry with more iterations
./scripts/run.sh --from-run run_20260328_143000_abc123 \
  --iterations 5

# Retry with a different image model
./scripts/run.sh --from-run run_20260328_143000_abc123 \
  --image-model gemini-2.5-flash-image
```

A new run ID is generated each time. The original run is never modified.

---

## Configuration

### API Key

PaperBanana reads `GOOGLE_API_KEY` from the environment. Set it via `.envrc` or export directly:

```bash
export GOOGLE_API_KEY="AIzaSy..."
```

### Model Config

The installer creates `PaperBanana/configs/model_config.yaml` with these defaults:

| Setting | Default | Notes |
|---------|---------|-------|
| `model_name` | `gemini-2.0-flash` | VLM for Planner, Stylist, Critic |
| `image_model_name` | `gemini-3-pro-image-preview` | Image generation model |

### Available Gemini Image Models (as of 2026-02-28)

| Model | Notes |
|-------|-------|
| `gemini-3-pro-image-preview` | **Recommended** — best quality |
| `gemini-2.5-flash-image` | Faster, lower quality |
| `gemini-3.1-flash-image-preview` | Experimental |
| ~~`gemini-2.0-flash-preview-image-generation`~~ | **404 — do not use** |

---

## Pipeline Architecture

```
Retriever → Planner → (Stylist) → Visualizer ↔ Critic (×N rounds)
```

| Agent | Role | Model |
|-------|------|-------|
| **Retriever** | Selects reference examples from PaperBananaBench (few-shot) | VLM |
| **Planner** | Converts methodology text + caption into detailed diagram description | VLM |
| **Stylist** | Refines description with NeurIPS-grade aesthetics | VLM |
| **Visualizer** | Renders the description as an image | Image gen model |
| **Critic** | Evaluates the image, suggests fixes, produces revised description | VLM |

The Visualizer ↔ Critic loop runs up to N rounds. If the Critic says "No changes needed", the loop stops early.

---

## Gotchas & Fixes

### 1. Planner crash without PaperBananaBench

**Problem**: With `--retrieval_setting none`, the Planner tries to open `ref.json` even when no references were retrieved.

**Fix**: `install.sh` applies `patches/planner_agent.patch` automatically. If installed manually: `git apply patches/planner_agent.patch`.

### 2. Image model 404

**Problem**: `gemini-2.0-flash-preview-image-generation` returns 404.

**Fix**: Use `gemini-3-pro-image-preview` (the installer does this automatically).

### 3. Critic parse failures

The Critic sometimes returns malformed JSON. The code catches this with `json_repair` and treats it as "No changes needed" — the previous iteration's image is used. Harmless.

### 4. Timezone override

`utils/config.py` sets `TZ=America/Los_Angeles`. Affects timestamps in result filenames. Harmless.

### 5. Short inputs fail

Under 200 words produces poor results. Always aim for 300+.

### 6. Gemini model names change

Google renames/deprecates models without warning. Check [Google AI Studio](https://aistudio.google.com/) for current names and update `PaperBanana/configs/model_config.yaml`.

---

## Directory Structure

```
paperbanana/
├── PaperBanana/               # Git clone (gitignored)
├── runs/                      # Run archive (gitignored)
│   └── run_YYYYMMDD_.../      # One dir per generation run
├── scripts/
│   ├── install.sh             # Automated installer
│   ├── run.sh                 # Full lifecycle wrapper
│   ├── extract_images.py      # Standalone image extractor
│   ├── _build_run_files.py    # Helper: builds input.json + run.json
│   ├── _extract_run_images.py # Helper: extracts images from result JSON
│   └── _finalize_manifest.py  # Helper: updates run.json with outputs
├── patches/
│   └── planner_agent.patch    # Planner crash fix
├── skill/
│   └── SKILL.md               # Claude Code skill
├── .envrc.template            # API key template
└── README.md                  # This file
```

---

## Claude Code Skill

A skill is included at `skill/SKILL.md`. It guides Claude through content preparation, generation via `run.sh`, and output verification.

To install, reference it in `.claude/settings.local.json`:
```json
{
  "skills": ["paperbanana/skill/SKILL.md"]
}
```
