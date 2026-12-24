"""CC0 Public-Domain exporters (Plain Text, USFM 3.0, JSON) for OpenBible flavors."""

from __future__ import annotations
import json
from collections import defaultdict
from typing import Any, Dict, List, Optional

from .canon import BY_NUMBER
from .db import get_conn


def export_flavor_data(
    flavor_slug: str,
    target_language_code: str = "en",
    model_id: Optional[str] = None,
    book_number: Optional[int] = None,
) -> Dict[str, Any]:
    """Fetch latest public CC0 translated verses for a flavor (never touches private reference Bibles)."""
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM flavors WHERE slug = %s", (flavor_slug,))
            flavor = cur.fetchone()
            if not flavor:
                raise KeyError(f"Unknown flavor: {flavor_slug}")

            params: List[Any] = [flavor_slug, target_language_code]
            filters = "WHERE flavor_slug = %s AND target_language_code = %s"
            if model_id:
                filters += " AND model_id = %s"
                params.append(model_id)
            if book_number:
                filters += " AND book_number = %s"
                params.append(book_number)

            # Pick latest verse per (book, chapter, verse) across models if model_id omitted
            cur.execute(
                f"""
                SELECT DISTINCT ON (book_number, chapter, verse)
                    book_number, chapter, verse, model_id, source_edition_code, translated_text, creed_score
                FROM v_latest_translations
                {filters}
                ORDER BY book_number, chapter, verse, created_at DESC
                """,
                params,
            )
            rows = cur.fetchall()

    return {"flavor": dict(flavor), "language": target_language_code, "verses": [dict(r) for r in rows]}


def format_as_txt(payload: Dict[str, Any]) -> str:
    fl = payload["flavor"]
    lines = [
        f"# {fl['display_name']} ({fl['short_code']}) — Axiom Interpretive Bible (AIB)",
        f"# License: CC0 1.0 Universal (Public Domain Dedication — Free to copy, print, modify, and use commercially)",
        f"# Tradition / Charter: {fl['tradition_family']}",
        f"# Root Manuscripts: NT={fl['source_edition_nt']}, OT={fl['source_edition_ot']} | Language: {payload['language']}",
        "",
    ]
    current_book = None
    current_ch = None
    for r in payload["verses"]:
        b_meta = BY_NUMBER[r["book_number"]]
        if (r["book_number"], r["chapter"]) != (current_book, current_ch):
            current_book, current_ch = r["book_number"], r["chapter"]
            lines.append(f"\n== {b_meta.name} {r['chapter']} ==")
        lines.append(f"{b_meta.code} {r['chapter']}:{r['verse']}\t{r['translated_text']}")
    return "\n".join(lines) + "\n"


def format_as_usfm(payload: Dict[str, Any]) -> str:
    fl = payload["flavor"]
    by_book: Dict[int, List[Dict[str, Any]]] = defaultdict(list)
    for r in payload["verses"]:
        by_book[r["book_number"]].append(r)

    blocks: List[str] = []
    for b_num, rows in sorted(by_book.items()):
        b_meta = BY_NUMBER[b_num]
        lines = [
            f"\\id {b_meta.code} {fl['short_code']} — Axiom Interpretive Bible: {fl['display_name']} (CC0 Public Domain)",
            "\\usfm 3.0",
            "\\ide UTF-8",
            f"\\h {b_meta.name}",
            f"\\mt1 {b_meta.name}",
        ]
        cur_ch = None
        for r in rows:
            if r["chapter"] != cur_ch:
                cur_ch = r["chapter"]
                lines.append(f"\\c {cur_ch}")
                lines.append("\\p")
            lines.append(f"\\v {r['verse']} {r['translated_text']}")
        blocks.append("\n".join(lines))
    return "\n\n".join(blocks) + "\n"


def format_as_json(payload: Dict[str, Any]) -> str:
    out = {
        "license": "CC0-1.0",
        "flavor": {
            "slug": payload["flavor"]["slug"],
            "short_code": payload["flavor"]["short_code"],
            "display_name": payload["flavor"]["display_name"],
            "tradition_family": payload["flavor"]["tradition_family"],
            "creed_summary": payload["flavor"]["creed_summary"],
            "axioms": payload["flavor"]["axioms"],
            "glossary_rules": payload["flavor"]["glossary_rules"],
        },
        "language": payload["language"],
        "verses": payload["verses"],
    }
    return json.dumps(out, ensure_ascii=False, indent=2, default=str)
