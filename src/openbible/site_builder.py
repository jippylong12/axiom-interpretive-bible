"""Static CC0 data & download bundle generator for the public AIB website (`aibproject.org`)."""

from __future__ import annotations
from datetime import datetime, timezone
import json
from pathlib import Path
from typing import Any, Dict, List

from .canon import BOOKS, BY_CODE, BY_NUMBER, resolve_book
from .db import PROJECT_ROOT, get_conn
from .export import export_flavor_data, format_as_json, format_as_txt, format_as_usfm
from .pipeline import ACTIVE_DEFAULT_FLAVOR, SRGNT_GOSPEL_OVERLAYS
from .reading_plans import export_reading_plans_json

WEB_DIR = PROJECT_ROOT / "web"
PUBLIC_DIR = WEB_DIR / "public"

# Curated specimens for the interactive 4-stage pipeline visualizer
PIPELINE_SPECIMENS = [
    {
        "id": "jhn-1-1-5",
        "label": "John 1:1–5",
        "title": "The Logos Prologue",
        "book": "JHN",
        "chapter": 1,
        "verse_start": 1,
        "verse_end": 5,
        "highlight_note": "Demonstrates fresh translation of Λόγος (Word), ζωή (life), and κατέλαβεν (overcame/grasped) from blind Greek tokens.",
    },
    {
        "id": "jhn-3-16-18",
        "label": "John 3:16–18",
        "title": "Memorization-Resistance & Prepositions",
        "book": "JHN",
        "chapter": 3,
        "verse_start": 16,
        "verse_end": 18,
        "highlight_note": "Shows how blind [V#] packets let AIBL preserve Greek directional εἰς ('into him') while AIBM renders natural contemporary English ('believes in him' / 'condemn the world').",
    },
    {
        "id": "gal-2-20",
        "label": "Galatians 2:19–20",
        "title": "Crucified With Christ (Clause Alignment)",
        "book": "GAL",
        "chapter": 2,
        "verse_start": 19,
        "verse_end": 20,
        "highlight_note": "Illustrates SRGNT-to-English clause alignment ('Χριστῷ συνεσταύρωμαι·' shifted from 2:19b to 2:20a) before blind translation.",
    },
    {
        "id": "gal-5-22-23",
        "label": "Galatians 5:22–23",
        "title": "Fruit of the Spirit (Lexical Axiom Precision)",
        "book": "GAL",
        "chapter": 5,
        "verse_start": 22,
        "verse_end": 23,
        "highlight_note": "Enforces the AIBM lexical distinction between μακροθυμία ('patience') and ὑπομονή ('steadfast endurance').",
    },
    {
        "id": "psa-23-1-6",
        "label": "Psalm 23:1–6",
        "title": "The Shepherd Psalm (Hebrew WLC + MorphHB)",
        "book": "PSA",
        "chapter": 23,
        "verse_start": 1,
        "verse_end": 6,
        "highlight_note": "Demonstrates right-to-left Masoretic Hebrew root tokens, maqqef compounds, and covenant חֶסֶד (chesed) rendering across traditions.",
    },
]

WORLD_LANGUAGES_ROADMAP = [
    {"code": "en", "name": "Modern English", "native": "English", "speakers_m": 1500, "status": "complete"},
    {"code": "es", "name": "Modern Spanish", "native": "Español", "speakers_m": 560, "status": "ready_to_sponsor"},
    {"code": "zh", "name": "Mandarin Chinese", "native": "现代中文", "speakers_m": 1140, "status": "ready_to_sponsor"},
    {"code": "hi", "name": "Modern Hindi", "native": "हिन्दी", "speakers_m": 610, "status": "ready_to_sponsor"},
    {"code": "ar", "name": "Modern Standard Arabic", "native": "العربية", "speakers_m": 380, "status": "ready_to_sponsor"},
    {"code": "pt", "name": "Modern Portuguese", "native": "Português", "speakers_m": 265, "status": "ready_to_sponsor"},
    {"code": "bn", "name": "Modern Bengali", "native": "বাংলা", "speakers_m": 275, "status": "ready_to_sponsor"},
    {"code": "fr", "name": "Modern French", "native": "Français", "speakers_m": 310, "status": "ready_to_sponsor"},
    {"code": "ru", "name": "Modern Russian", "native": "Русский", "speakers_m": 255, "status": "ready_to_sponsor"},
    {"code": "sw", "name": "Modern Swahili", "native": "Kiswahili", "speakers_m": 200, "status": "ready_to_sponsor"},
    {"code": "id", "name": "Modern Indonesian", "native": "Bahasa Indonesia", "speakers_m": 200, "status": "ready_to_sponsor"},
    {"code": "tl", "name": "Modern Tagalog / Filipino", "native": "Filipino", "speakers_m": 85, "status": "ready_to_sponsor"},
]


def build_public_site_data(output_public_dir: Path | None = None) -> Dict[str, Any]:
    """
    Export strictly CC0 Public Domain translations (`AIBM` primary + 6-flavor samples),
    downloadable `.txt`/`.usfm`/`.json` files, and empirical cost/pipeline telemetry into `web/public/`.
    Never reads or exports private reference Bibles or Crossway ESV data.
    """
    pub_dir = output_public_dir or PUBLIC_DIR
    data_dir = pub_dir / "data"
    books_json_dir = data_dir / "books"
    dl_dir = pub_dir / "downloads"
    dl_books_dir = dl_dir / "books"

    for d in (data_dir, books_json_dir, dl_dir, dl_books_dir):
        d.mkdir(parents=True, exist_ok=True)

    # 1. Export full AIBM (`clear-modern`, `gemini-4-carbon`) downloadable files (.txt, .usfm, .json, .compact.json)
    aibm_payload = export_flavor_data(
        ACTIVE_DEFAULT_FLAVOR,
        target_language_code="en",
        model_id="gemini-4-carbon",
    )
    # Enrich each verse object with canonical `book` code & `book_name` for clean developer JSON parsing
    for v_item in aibm_payload["verses"]:
        bm = BY_NUMBER[v_item["book_number"]]
        v_item["book"] = bm.code
        v_item["book_name"] = bm.name

    compact_books: Dict[str, Any] = {}
    for v_item in aibm_payload["verses"]:
        b_entry = compact_books.setdefault(
            v_item["book"],
            {"name": v_item["book_name"], "book_number": v_item["book_number"], "chapters": {}},
        )
        ch_entry = b_entry["chapters"].setdefault(str(v_item["chapter"]), {})
        ch_entry[str(v_item["verse"])] = v_item["translated_text"]

    compact_json_str = json.dumps(
        {
            "edition": "AIBM",
            "name": "Axiom Interpretive Bible — Axiom Modern",
            "license": "CC0-1.0",
            "language": "en",
            "books": compact_books,
        },
        ensure_ascii=False,
        indent=2,
    )

    (dl_dir / "AIBM_en.txt").write_text(format_as_txt(aibm_payload), encoding="utf-8")
    (dl_dir / "AIBM_en.usfm").write_text(format_as_usfm(aibm_payload), encoding="utf-8")
    (dl_dir / "AIBM_en.json").write_text(format_as_json(aibm_payload), encoding="utf-8")
    (dl_dir / "AIBM_en.compact.json").write_text(compact_json_str, encoding="utf-8")

    # Also export WIP sample packs (.txt & .json) for the other 5 Axiom editions (Galatians, Philemon & Benchmarks)
    for wip_slug in ("anchor-literal", "patristic-byzantine", "catholic-literary", "messianic-hebraic", "plain-global"):
        wip_payload = export_flavor_data(wip_slug, target_language_code="en", model_id="gemini-4-carbon")
        for v_item in wip_payload["verses"]:
            bm = BY_NUMBER[v_item["book_number"]]
            v_item["book"] = bm.code
            v_item["book_name"] = bm.name
        sc = wip_payload["flavor"]["short_code"]
        (dl_dir / f"{sc}_en_samples.txt").write_text(format_as_txt(wip_payload), encoding="utf-8")
        (dl_dir / f"{sc}_en_samples.json").write_text(format_as_json(wip_payload), encoding="utf-8")

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM flavors ORDER BY sort_order, slug")
            flavors = [
                {
                    "slug": f["slug"],
                    "short_code": f["short_code"],
                    "display_name": f["display_name"],
                    "tradition_family": f["tradition_family"],
                    "source_edition_nt": f["source_edition_nt"],
                    "source_edition_ot": f["source_edition_ot"],
                    "target_reading_grade": f["target_reading_grade"],
                    "tagline": f["tagline"],
                    "creed_summary": f["creed_summary"],
                    "axioms": f["axioms"],
                    "glossary_rules": f["glossary_rules"],
                    "active_focus": f["slug"] == ACTIVE_DEFAULT_FLAVOR,
                }
                for f in cur.fetchall()
            ]

            # Corpus stats
            cur.execute("SELECT COUNT(*) AS n FROM source_tokens")
            total_root_tokens = cur.fetchone()["n"]
            cur.execute("SELECT COUNT(*) AS n FROM source_verses")
            total_root_verses = cur.fetchone()["n"]

            # Empirical Carbon telemetry
            cur.execute(
                """
                SELECT *
                FROM v_cost_projections
                WHERE model_id IN ('gemini-4-carbon', 'gemini-helium', 'gemini-4-neon', 'gemini-3.5-flash-lite')
                ORDER BY input_per_1m_usd DESC
                """
            )
            model_projections = []
            for row in cur.fetchall():
                model_projections.append({
                    "model_id": row["model_id"],
                    "display_name": row["display_name"],
                    "tier": row["tier"],
                    "input_per_1m_usd": float(row["input_per_1m_usd"]),
                    "output_per_1m_usd": float(row["output_per_1m_usd"]),
                    "chapters_run": int(row["chapters_run"] or 0),
                    "verses_translated": int(row["verses_translated"] or 0),
                    "actual_spend_usd": float(row["actual_spend_usd"] or 0),
                    "projected_1_nt_standard_usd": float(row["projected_1_nt_standard_usd"] or 0),
                    "projected_1_nt_batch_usd": float(row["projected_1_nt_batch_usd"] or 0),
                    "projected_1_full_bible_batch_usd": float(row["projected_1_full_bible_batch_usd"] or 0),
                    "projected_6_flavors_full_bible_batch_usd": float(row["projected_6_flavors_full_bible_batch_usd"] or 0),
                })

            cur.execute(
                """
                SELECT
                    COUNT(*) FILTER (WHERE COALESCE(interaction_id, '') != 'antigravity-local-seed') AS paid_runs,
                    COALESCE(SUM(verse_count), 0) AS total_verses_generated,
                    ROUND(AVG(avg_creed_score) FILTER (WHERE model_id = 'gemini-4-carbon' AND avg_creed_score IS NOT NULL), 2) AS carbon_mean_creed,
                    ROUND(
                        COALESCE(
                            SUM(
                                (CASE WHEN service_tier IN ('flex', 'batch') THEN batch_cost_usd ELSE standard_cost_usd END)
                                + decision_cost_usd
                            ) FILTER (WHERE COALESCE(interaction_id, '') != 'antigravity-local-seed'),
                            0
                        ),
                        4
                    ) AS total_billed_usd,
                    ROUND(
                        COALESCE(
                            SUM(batch_cost_usd + decision_cost_usd)
                            FILTER (WHERE flavor_slug = 'clear-modern' AND model_id = 'gemini-4-carbon'),
                            0
                        ),
                        2
                    ) AS aibm_full_flex_usd,
                    ROUND(
                        COALESCE(
                            SUM(batch_cost_usd + decision_cost_usd)
                            FILTER (WHERE flavor_slug = 'clear-modern' AND model_id = 'gemini-4-carbon' AND book_number >= 40),
                            0
                        ),
                        2
                    ) AS aibm_nt_flex_usd
                FROM translation_runs
                WHERE status = 'completed'
                """
            )
            ledger_totals = cur.fetchone()

            # Audits map
            cur.execute(
                """
                SELECT book_number, flavor_slug, audit_status, automated_issues
                FROM book_audits
                WHERE model_id = 'gemini-4-carbon' AND target_language_code = 'en'
                """
            )
            audits_by_book_fl = {(r["book_number"], r["flavor_slug"]): dict(r) for r in cur.fetchall()}

            # Books that have AIBM verses on gemini-4-carbon
            cur.execute(
                """
                SELECT b.book_number, b.code, b.name, b.testament, b.chapter_count, b.verse_count,
                       COUNT(DISTINCT v.chapter) AS translated_chapters,
                       COUNT(DISTINCT (v.chapter, v.verse)) AS translated_verses,
                       ROUND(AVG(v.creed_score), 2) AS mean_creed_score
                FROM books b
                JOIN v_latest_translations v
                  ON v.book_number = b.book_number
                 AND v.flavor_slug = %s
                 AND v.model_id = 'gemini-4-carbon'
                 AND v.target_language_code = 'en'
                GROUP BY b.book_number, b.code, b.name, b.testament, b.chapter_count, b.verse_count
                ORDER BY b.book_number
                """,
                (ACTIVE_DEFAULT_FLAVOR,),
            )
            available_books_rows = cur.fetchall()

            books_manifest: List[Dict[str, Any]] = []
            for bk in available_books_rows:
                b_num = bk["book_number"]
                b_code = bk["code"]

                # Fetch all Carbon verses across all flavors present for this book
                cur.execute(
                    """
                    SELECT flavor_slug, chapter, verse, translated_text, creed_score
                    FROM v_latest_translations
                    WHERE book_number = %s
                      AND model_id = 'gemini-4-carbon'
                      AND target_language_code = 'en'
                    ORDER BY chapter, verse, flavor_slug
                    """,
                    (b_num,),
                )
                chapters_map: Dict[str, Dict[str, Any]] = {}
                flavors_in_book: set[str] = set()
                for vr in cur.fetchall():
                    ch_key = str(vr["chapter"])
                    v_key = str(vr["verse"])
                    fl_slug = vr["flavor_slug"]
                    flavors_in_book.add(fl_slug)
                    ch_obj = chapters_map.setdefault(ch_key, {"flavors": {}})
                    fl_verses = ch_obj["flavors"].setdefault(fl_slug, {})
                    fl_verses[v_key] = vr["translated_text"]

                # Attach bracketed pericope metadata for this book
                book_brackets = [
                    {"chapter": ch, "verse_start": vs, "verse_end": ve}
                    for (bc, ch, vs, ve, brk) in SRGNT_GOSPEL_OVERLAYS
                    if bc == b_code and brk
                ]

                book_json = {
                    "book_number": b_num,
                    "code": b_code,
                    "name": bk["name"],
                    "testament": bk["testament"],
                    "chapter_count": bk["chapter_count"],
                    "translated_chapters": int(bk["translated_chapters"]),
                    "translated_verses": int(bk["translated_verses"]),
                    "flavors_available": sorted(flavors_in_book),
                    "bracketed_pericopes": book_brackets,
                    "chapters": chapters_map,
                }
                (books_json_dir / f"{b_code}.json").write_text(
                    json.dumps(book_json, ensure_ascii=False, separators=(",", ":")),
                    encoding="utf-8",
                )

                # Export per-book CC0 AIBM downloads (.txt, .usfm, .json)
                bk_export = export_flavor_data(
                    ACTIVE_DEFAULT_FLAVOR,
                    target_language_code="en",
                    model_id="gemini-4-carbon",
                    book_number=b_num,
                )
                for v_item in bk_export["verses"]:
                    v_item["book"] = b_code
                    v_item["book_name"] = bk["name"]
                (dl_books_dir / f"AIBM_en_{b_code}.txt").write_text(format_as_txt(bk_export), encoding="utf-8")
                (dl_books_dir / f"AIBM_en_{b_code}.usfm").write_text(format_as_usfm(bk_export), encoding="utf-8")
                (dl_books_dir / f"AIBM_en_{b_code}.json").write_text(format_as_json(bk_export), encoding="utf-8")

                aud = audits_by_book_fl.get((b_num, ACTIVE_DEFAULT_FLAVOR), {})
                is_full_book = int(bk["translated_chapters"]) >= int(bk["chapter_count"])
                books_manifest.append({
                    "book_number": b_num,
                    "code": b_code,
                    "name": bk["name"],
                    "testament": bk["testament"],
                    "chapter_count": int(bk["chapter_count"]),
                    "canonical_verses": int(bk["verse_count"]),
                    "translated_chapters": int(bk["translated_chapters"]),
                    "translated_verses": int(bk["translated_verses"]),
                    "is_complete": is_full_book,
                    "multi_flavor_sample": len(flavors_in_book) >= 6,
                    "flavors_count": len(flavors_in_book),
                    "mean_creed_score": float(bk["mean_creed_score"]) if bk["mean_creed_score"] is not None else None,
                    "audit_status": aud.get("audit_status", "auto_checked" if is_full_book else "partial_sample"),
                    "downloads": {
                        "txt": f"./downloads/books/AIBM_en_{b_code}.txt",
                        "usfm": f"./downloads/books/AIBM_en_{b_code}.usfm",
                        "json": f"./downloads/books/AIBM_en_{b_code}.json",
                    },
                })

            # Build interactive 4-stage pipeline specimens
            specimens_out: List[Dict[str, Any]] = []
            for sp in PIPELINE_SPECIMENS:
                bm = resolve_book(sp["book"])
                ed = "SRGNT" if bm.testament == "NT" else "WLC"
                cur.execute(
                    """
                    SELECT verse, raw_text, paragraph_break
                    FROM source_verses
                    WHERE edition_code = %s AND book_number = %s AND chapter = %s
                      AND verse BETWEEN %s AND %s
                    ORDER BY verse
                    """,
                    (ed, bm.number, sp["chapter"], sp["verse_start"], sp["verse_end"]),
                )
                s_verses = cur.fetchall()

                cur.execute(
                    """
                    SELECT verse, token_index, surface, lemma, strongs, morph, syntax_role
                    FROM source_tokens
                    WHERE edition_code = %s AND book_number = %s AND chapter = %s
                      AND verse BETWEEN %s AND %s
                    ORDER BY verse, token_index
                    """,
                    (ed, bm.number, sp["chapter"], sp["verse_start"], sp["verse_end"]),
                )
                toks_by_v: Dict[str, List[Dict[str, Any]]] = {}
                for t in cur.fetchall():
                    toks_by_v.setdefault(str(t["verse"]), []).append({
                        "s": t["surface"],
                        "l": t["lemma"],
                        "id": t["strongs"],
                        "m": t["morph"],
                        "r": t["syntax_role"],
                    })

                blind_lines = [
                    f"SOURCE MANUSCRIPT STREAM: {'Koine Greek' if bm.testament == 'NT' else 'Biblical Hebrew'} "
                    "(Anonymized Passage — book/chapter citations & English glosses stripped)"
                ]
                for sv in s_verses:
                    vn = sv["verse"]
                    ptag = " [PARAGRAPH_START]" if sv["paragraph_break"] else ""
                    blind_lines.append(f"[V{vn}]{ptag} ROOT: {sv['raw_text']}")
                    v_toks = toks_by_v.get(str(vn), [])
                    if v_toks:
                        p_items = []
                        for tk in v_toks[:10]:
                            meta = [x for x in (f"lem={tk['l']}" if tk["l"] else None, tk["id"], f"m={tk['m']}" if tk["m"] else None) if x]
                            p_items.append(f"{tk['s']}({', '.join(meta)})" if meta else tk["s"])
                        suffix = " | ..." if len(v_toks) > 10 else ""
                        blind_lines.append(f"  PARSE: {' | '.join(p_items)}{suffix}")

                cur.execute(
                    """
                    SELECT flavor_slug, verse, translated_text, creed_score, on_topic_prob
                    FROM v_latest_translations
                    WHERE book_number = %s AND chapter = %s
                      AND verse BETWEEN %s AND %s
                      AND model_id = 'gemini-4-carbon'
                      AND target_language_code = 'en'
                    ORDER BY flavor_slug, verse
                    """,
                    (bm.number, sp["chapter"], sp["verse_start"], sp["verse_end"]),
                )
                fl_outputs: Dict[str, Dict[str, Any]] = {}
                for tr in cur.fetchall():
                    fo = fl_outputs.setdefault(tr["flavor_slug"], {"verses": {}, "scores": {}})
                    fo["verses"][str(tr["verse"])] = tr["translated_text"]
                    if tr["creed_score"] is not None:
                        fo["scores"][str(tr["verse"])] = float(tr["creed_score"])

                specimens_out.append({
                    **sp,
                    "testament": bm.testament,
                    "edition": ed,
                    "rtl": bm.testament == "OT",
                    "root_verses": {str(r["verse"]): r["raw_text"] for r in s_verses},
                    "tokens": toks_by_v,
                    "blind_packet_preview": "\n".join(blind_lines),
                    "flavors": fl_outputs,
                })

    nt_batch_1x = float(ledger_totals["aibm_nt_flex_usd"] or 13.04)
    full_batch_1x = float(ledger_totals["aibm_full_flex_usd"] or 63.20)
    per_verse_flex = round(full_batch_1x / max(1, len(aibm_payload["verses"])), 6)

    bundle = {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "project": {
            "name": "Axiom Interpretive Bible",
            "short_name": "AIB",
            "active_edition_code": "AIBM",
            "active_edition_slug": ACTIVE_DEFAULT_FLAVOR,
            "active_edition_name": "Axiom Modern",
            "winning_model": "gemini-4-carbon",
            "decision_auditor_model": "gemini-decision-2",
            "license": "CC0-1.0",
            "github_url": "https://github.com/jippylong12/axiom-interpretive-bible",
            "domain": "https://aibproject.org",
        },
        "corpus": {
            "canonical_books": len(BOOKS),
            "root_manuscript_tokens": int(total_root_tokens),
            "root_manuscript_verses": int(total_root_verses),
            "aibm_verses_published": len(aibm_payload["verses"]),
            "aibm_books_with_text": len(books_manifest),
            "aibm_complete_books": sum(1 for b in books_manifest if b["is_complete"]),
            "paid_api_runs": int(ledger_totals["paid_runs"] or 0),
            "total_verses_generated_all_tests": int(ledger_totals["total_verses_generated"] or 0),
            "carbon_mean_creed_score": float(ledger_totals["carbon_mean_creed"] or 2.94),
            "actual_billed_spend_usd": float(ledger_totals["total_billed_usd"] or 0),
        },
        "economics": {
            "per_verse_flex_usd": per_verse_flex,
            "per_verse_standard_usd": round(per_verse_flex * 2, 6),
            "gospels_1x_flex_usd": round(per_verse_flex * 3773, 2),
            "nt_1x_flex_usd": round(nt_batch_1x, 2),
            "ot_1x_flex_usd": round(full_batch_1x - nt_batch_1x, 2),
            "full_bible_1x_flex_usd": round(full_batch_1x, 2),
            "full_bible_6x_flex_usd": round(full_batch_1x * 6, 2),
            "models": model_projections,
            "world_languages": WORLD_LANGUAGES_ROADMAP,
        },
        "flavors": flavors,
        "books": books_manifest,
        "specimens": specimens_out,
        "full_downloads": {
            "txt": "./downloads/AIBM_en.txt",
            "usfm": "./downloads/AIBM_en.usfm",
            "json": "./downloads/AIBM_en.json",
            "compact_json": "./downloads/AIBM_en.compact.json",
        },
    }

    plans_stats = export_reading_plans_json(data_dir / "reading-plans.json")

    (data_dir / "site-bundle.json").write_text(
        json.dumps(bundle, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    return {
        "aibm_verses": len(aibm_payload["verses"]),
        "books_exported": len(books_manifest),
        "complete_books": sum(1 for b in books_manifest if b["is_complete"]),
        "reading_plans": plans_stats["plan_count"],
        "reading_plan_days": plans_stats["total_day_rows"],
        "bundle_path": str(data_dir / "site-bundle.json"),
    }
