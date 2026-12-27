# Axiom Interpretive Bible (`AIB`)

**Axiom Interpretive Bible (`AIB`)** is an open-source (**CC0 1.0 Universal Public Domain**) modern English Bible translated directly from ancient Hebrew, Aramaic, and Koine Greek morphological manuscripts through explicit, version-controlled interpretive rules (*axioms*).

- **Public Web Edition & Downloads:** [https://aibproject.org](https://aibproject.org)
- **iOS Native App (`Swift 6` & `SwiftUI`, 100% Offline SQLite):** [App Store (`org.aibproject.ios`)](https://apps.apple.com/us/app/axiom-interpretive-bible/id6852313995)
- **Android Native App (`Kotlin` & `Jetpack Compose`, 100% Offline SQLite):** [Google Play (`org.aibproject.android`)](https://play.google.com/store/apps/details?id=org.aibproject.android)

---

## Final 66-Book Canon & Empirical Cost Ledger

Every API call, token count, and per-verse Creed audit score is logged in PostgreSQL (`openbible_local`):

| Metric | Measured Final Total |
| :--- | ---: |
| **Canonical Books Completed (`AIBM` Main Edition)** | **`66 / 66`** (`39` OT + `27` NT) |
| **Canonical Chapters / Verses (`AIBM`)** | **`1,189` chapters · `31,085` verses** |
| **Root Manuscript Corpus Tokens** | **`580,657` tokens** (`SRGNT`, `MACULA_GREEK`, `BYZ_RP`, `WLC` + MorphHB) |
| **Built-In Offline Reading Plans** | **`60` plans · `3,191` daily schedules** (`3` to `365` days) |
| **Mean Per-Verse Creed Fidelity (`gemini-decision-2`)** | **`2.38 / 3.00`** (`0` audit errors, `0` missing verses) |
| **Reproducible 66-Book `AIBM` Cost (50% Flex + Decision 2)** | **`$63.20`** (`$0.00203` / verse · `$13.04` NT + `$50.16` OT) |
| **Actual Billed `AIBM` Production Spend** | **`$64.41`** (`1,236` runs; includes early Standard-tier chapters & repairs) |
| **All-In Project Spend (incl. 4-Model R&D + 5 WIP Previews)** | **`$67.95`** (`1,323` total runs; `$3.54` R&D & preview samples, `$1.17` Decision-2 rubric scoring) |

### Full-Bible Download Sizes (`web/public/downloads/`)

| Format | Uncompressed | Gzipped |
| :--- | ---: | ---: |
| Plain Text (`AIBM_en.txt`) | `4.19 MiB` | `1.34 MiB` |
| Compact Developer JSON (`AIBM_en.compact.json`) | `4.50 MiB` | `1.33 MiB` |
| Full Metadata JSON (`AIBM_en.json`) | `11.58 MiB` | `1.69 MiB` |
| USFM 3.0 Typesetting (`AIBM_en.usfm`) | `4.08 MiB` | `1.30 MiB` |

---

## Architecture

1. **Blind Root-Manuscript Gate (`src/openbible/pipeline.py`):** Strips book titles, chapter numbers, verse citations, and English interlinear glosses into anonymized `[V1]…[VN]` Greek/Hebrew morphological packets before prompting `gemini-4-carbon` (`medium` thinking), preventing recall of memorized copyrighted translations.
2. **Explicit Axiom Charters (`src/openbible/creeds.py`):** Publishes inspectable syntax rules, textual-apparatus policies (`[[double brackets]]` for major manuscript variants), and lexical distinctness glossaries across **one dedicated 66-book main Bible (`AIBM` — AIB Modern)** and **five specialized Work-in-Progress preview editions** (`AIBL`, `AIBP`, `AIBC`, `AIBH`, `AIBG`).
3. **Independent Rubric Verification (`src/openbible/audit.py`):** Scores every verse independently with `gemini-decision-2` (`0–3` Creed adherence + on-topic probability) alongside deterministic apparatus, capitalization, and completeness checks.
4. **100% Offline Native Mobile Apps (`ios/` & `android/`):** Purely native SwiftUI (GRDB + SQLite FTS5) and Kotlin Jetpack Compose (Room + SQLite FTS4) readers with zero network permissions, four-color verse/phrase highlights, 4,000-character study notes, and 60 offline reading plans.

---

## Quick Start (Local Pipeline & Verification)

```bash
# 1. Install Python dependencies
uv sync

# 2. Initialize PostgreSQL schema & ingest open Greek/Hebrew manuscript corpora
uv run openbible ingest

# 3. Run Python, Web, iOS, and Android test suites
uv run python -m unittest discover -s tests
node --test web/test/plans-page.test.mjs
swift test --package-path ios/Packages/AIBCore
(cd android && ./gradlew testDebugUnitTest)

# 4. Build static site assets & offline mobile SQLite seeds
uv run python -c "from openbible.site_builder import build_public_site_data; build_public_site_data()"
python3 ios/Scripts/build_seed_sqlite.py
python3 android/scripts/build_seed_sqlite.py
```

## License

All Axiom Interpretive Bible (`AIB`) Scripture translations and exported datasets are dedicated to the worldwide Public Domain under **[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/)**.
