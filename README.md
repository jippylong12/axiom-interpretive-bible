# AIB — Axiom Interpretive Bible

**Axiom Interpretive Bible (`AIB`)** (`AIBL`, `AIBM`, `AIBP`, `AIBC`, `AIBH`, `AIBG`) translates directly from open-source **Hebrew, Aramaic, and Greek root manuscripts** into **six distinct, axiom-governed translation editions** (released to **CC0 Public Domain**), built on **PostgreSQL** (`openbible_local`) and the **Gemini 4 Interactions & Decisions APIs** (`gemini-4-carbon`, `gemini-4-neon`, `gemini-helium`, and `gemini-decision-2`).

## Why?

1. **Zero Licensing Walls:** Modern readable Bibles shouldn't be locked behind restrictive quote limits and commercial royalties.
2. **Transparent Biases ("Flavor Creeds"):** Instead of one closed-door committee hiding its compromises, OpenBible publishes explicit, inspectable **Translation Creeds & Lexical Axioms** across 6 distinct translation styles and historic traditions.
3. **Blind Root-Text Safeguarding (No Memorization Cheating):** Book names and verse citations are stripped before drafting; Gemini translates anonymized Greek/Hebrew tokens (`[V1]`, `[V2]`, ...) enriched with syntax trees, morphology, and root lexicons.
4. **Language-Agnostic & Cost-Tracked:** Every run logs exact input, cached, thinking, and output tokens in PostgreSQL with empirical cost projections for the New Testament and Whole Bible—and works for any target language (`--lang es --lang-name "Modern Spanish"`).

## Quick Start

```bash
# 1. Install dependencies
uv sync

# 2. Initialize PostgreSQL database & ingest all root Greek/Hebrew + reference Bibles
uv run openbible ingest

# 3. Launch the local Side-by-Side Reader & Cost Telemetry Bench
uv run openbible serve --port 8420

# 4. Run a live Gemini translation test (requires GEMINI_API_KEY in .env)
uv run openbible translate --book PHM --chapter 1 --flavors all --model gemini-helium --evaluate

# 5. Import any personal local comparison Bible (flagged private, excluded from exports)
uv run openbible import-ref --code MY_REF --name "My Familiar Version" --file data/private_refs/my.tsv
```
