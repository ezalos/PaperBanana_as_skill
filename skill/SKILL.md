---
name: paperbanana
description: Generate academic-quality diagrams and infographics using the Official PaperBanana (dwzhu-pku) multi-agent pipeline with Gemini. Use when creating method diagrams, pipeline visualizations, framework illustrations, or any academic infographic. Triggers on diagram generation, infographic creation, PaperBanana usage, or visual figure generation for slides and papers.
user-invocable: true
allowed-tools: Bash, Read, Write, Glob, Grep
---

# PaperBanana Diagram Generation

Generate academic-quality diagrams using the Official PaperBanana multi-agent pipeline (Retriever → Planner → Stylist → Visualizer ↔ Critic).

## Prerequisites Check

Before starting, verify the installation:

```bash
PACKAGE_DIR="$(git rev-parse --show-toplevel)/paperbanana"
test -d "$PACKAGE_DIR/PaperBanana/.venv" && echo "OK: PaperBanana installed" || echo "NOT FOUND: Run paperbanana/scripts/install.sh"
echo "$GOOGLE_API_KEY" | head -c 10 && echo "... (key set)" || echo "NOT SET: source .envrc"
```

If not installed, run `paperbanana/scripts/install.sh`.

## Workflow

### Step 1: Prepare Content

Write a **300+ word** description file. Structure it as:

```
Context:
This diagram illustrates [concept] for [audience]. The visual should be
[accessible/technical/etc.] and oriented toward [goal].

Elements to represent:
1. [Component 1] — [short description]
2. [Component 2] — [short description]
3. [Component 3] — [short description]
[... at least 4-5 components]

Hierarchy:
- Primary: [what should dominate visually]
- Secondary: [supporting elements]
- Optional: [annotations, examples]

Flow:
[Describe connections: what leads to what, in what order]

Annotations:
- Key figures to include: [if applicable]
- Example companies: [if applicable]
- Keywords: [important technical terms]
```

Write this to a temp file, e.g. `/tmp/diagram-input.txt`.

### Caption Formula (--caption)

The caption is NOT a title — it is a **communicative intent**:

**Formula**: `"[Action verb] [what] by [how] to [goal]"`

Good examples:
- "Illustrate the three-step RAG pipeline showing how user queries flow through retrieval, augmentation, and generation to produce sourced answers"
- "Visualize the four EU AI Act risk tiers from minimal to unacceptable, showing examples and obligations at each level"

Bad examples:
- "RAG architecture" (too vague)
- "EU AI Act risk levels" (just a title, no communicative intent)

### Step 2: Run Generation

```bash
paperbanana/scripts/run.sh \
  --content-file /tmp/diagram-input.txt \
  --caption "Illustrate the three-step RAG pipeline..." \
  --filename rag-pipeline \
  --iterations 3 \
  --dest slides/session-XX/assets/infographics/
```

**Expected runtime**: ~3-5 minutes per diagram.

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
| `--dest DIR` | | Auto-copy final image here as `<filename>_<run_id>.png` |
| `--from-run RUN_ID` | | Reuse inputs/flags from a previous run |

### Step 3: Verify Output

The script prints the path to `final.png`. Check:
1. Is the image readable at half-slide size?
2. Are all key elements present and correctly labeled?

Reference in a slide:
```markdown
![bg right:55% contain](assets/infographics/rag-pipeline_run_20260318_143000_abc123.png)
```

## Reviewing Previous Runs

```bash
# List recent runs
ls -t paperbanana/runs/ | head -10

# Read a run's manifest
cat paperbanana/runs/<run_id>/run.json

# View inputs used
cat paperbanana/runs/<run_id>/input.txt

# Retry with different caption
paperbanana/scripts/run.sh \
  --from-run <run_id> \
  --caption "New caption here"

# Retry with more iterations
paperbanana/scripts/run.sh \
  --from-run <run_id> \
  --iterations 5
```

The `--from-run` flag reads the previous `run.json` and reuses all inputs/flags. Any flag you pass explicitly overrides the previous value. A new run ID is generated — the original run is never modified.

## Run Archive Structure

Each run is archived at `paperbanana/runs/<run_id>/`:

```
run_20260328_143000_abc123/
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

## Quality Checklists

**Before generation**:
1. Is the content **300+ words**?
2. Does the caption describe **communicative intent** (not just a title)?
3. Is `GOOGLE_API_KEY` exported?

**After generation**:
1. Is the final image readable at half-slide size?
2. Are all key elements present and correctly labeled?
3. Was the image deployed to the right `assets/infographics/` directory?

## When to Use PaperBanana

**YES — generate an infographic** when:
- Framework with **4+ components** (e.g., AI Canvas, CRISP-DM)
- Decision tree with **3+ branches** (e.g., risk levels, model selection)
- Layered architecture (e.g., AI value chain, tech stack)
- Complex process flow that would need a heavy table (5+ columns)

**NO — use simpler alternatives** when:
- Simple 2-column comparison → use a Markdown table
- Pure statistics / market figures → use bullet points with bold numbers
- Linear sequence with < 4 steps → use numbered bullets
- Company spotlight → use `cols` layout (facts | analysis)

## Gotchas

1. **planner_agent.py crash**: When using `--retrieval_setting none`, the Planner may crash trying to open `ref.json`. The `install.sh` script applies a patch to fix this. If running unpatched, use `--retrieval_setting none` and ensure `data/PaperBananaBench/` does not exist.

2. **Image model 404**: `gemini-2.0-flash-preview-image-generation` returns 404. Use `gemini-3-pro-image-preview` in `configs/model_config.yaml`.

3. **Critic parse failures**: The Critic sometimes returns malformed JSON. The code catches this with `json_repair` and treats it as "No changes needed" — the previous iteration's image is used. This is harmless.

4. **Timezone override**: `utils/config.py` line 44 sets `TZ=America/Los_Angeles`, affecting result filenames. Harmless but worth knowing.

5. **Short inputs fail**: Input text under 200 words produces poor results. Always aim for 300+.

6. **Gemini model names change**: Check Google's docs if you get model-not-found errors. As of 2026-02-28, working models: `gemini-3-pro-image-preview`, `gemini-2.5-flash-image`, `gemini-3.1-flash-image-preview`.
