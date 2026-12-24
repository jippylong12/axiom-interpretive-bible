"""Automated pre- and post-batching gotcha auditor for translated Bible books."""

from __future__ import annotations
import re
from typing import Any, Dict, List

from .canon import resolve_book
from .db import get_conn

BANNED_ARCHAISMS = re.compile(
    r"\b(unto|brethren|wherefore|aught|thou|thee|thy|thine|hath|doth|saith|verily|begotten)\b",
    re.IGNORECASE,
)
LEAKED_MARKUP = re.compile(r"(\[V\d+\]|\[PARAGRAPH|\[\d+\]|\*\s|Footnote:)", re.IGNORECASE)


def audit_translated_book(
    book_id: str | int,
    model_id: str = "gemini-4-carbon",
    lang: str = "en",
) -> Dict[str, Any]:
    """Scan all translated chapters/flavors of a book for missing verses, archaisms, length anomalies, and glossary compliance."""
    book = resolve_book(book_id)
    findings: List[Dict[str, Any]] = []

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT slug, short_code, source_edition_nt, source_edition_ot FROM flavors ORDER BY sort_order")
            flavors = cur.fetchall()

            for fl in flavors:
                ed = fl["source_edition_nt"] if book.testament == "NT" else fl["source_edition_ot"]
                cur.execute(
                    """
                    SELECT chapter, verse, raw_text
                    FROM source_verses
                    WHERE edition_code = %s AND book_number = %s
                    ORDER BY chapter, verse
                    """,
                    (ed, book.number),
                )
                src_rows = {(r["chapter"], r["verse"]): r["raw_text"] for r in cur.fetchall()}

                cur.execute(
                    """
                    SELECT chapter, verse, translated_text, creed_score
                    FROM v_latest_translations
                    WHERE book_number = %s AND flavor_slug = %s AND model_id = %s AND target_language_code = %s
                    ORDER BY chapter, verse
                    """,
                    (book.number, fl["slug"], model_id, lang),
                )
                tr_rows = {(r["chapter"], r["verse"]): r for r in cur.fetchall()}

                missing = [f"{c}:{v}" for (c, v) in sorted(src_rows) if (c, v) not in tr_rows]
                if missing:
                    findings.append({
                        "severity": "ERROR",
                        "flavor": fl["short_code"],
                        "check": "missing_verses",
                        "detail": f"Missing {len(missing)} verse(s): {', '.join(missing[:8])}",
                    })

                for (ch, v), row in sorted(tr_rows.items()):
                    txt = row["translated_text"]
                    src_txt = src_rows.get((ch, v), "")
                    src_words = max(1, len(src_txt.split()))
                    tr_words = len(txt.split())

                    # Allow 'begotten' only when 'only-begotten' is intentional in traditional flavors
                    arch_matches = [
                        m.group(0) for m in BANNED_ARCHAISMS.finditer(txt)
                        if m.group(0).lower() != "begotten"
                    ]
                    if arch_matches:
                        findings.append({
                            "severity": "WARN",
                            "flavor": fl["short_code"],
                            "ref": f"{book.code} {ch}:{v}",
                            "check": "archaism_leak",
                            "detail": f"Found banned archaic word(s) {arch_matches}: {txt[:90]}",
                        })

                    if LEAKED_MARKUP.search(txt):
                        findings.append({
                            "severity": "ERROR",
                            "flavor": fl["short_code"],
                            "ref": f"{book.code} {ch}:{v}",
                            "check": "markup_leak",
                            "detail": f"Leaked prompt marker or bracket: {txt[:90]}",
                        })

                    # Compression check (< 45% of Greek/Hebrew word count on >= 8-word root verse flags possible dropped clause)
                    if src_words >= 8 and (tr_words / src_words) < 0.45:
                        findings.append({
                            "severity": "WARN",
                            "flavor": fl["short_code"],
                            "ref": f"{book.code} {ch}:{v}",
                            "check": "possible_dropped_clause",
                            "detail": f"Short output ({tr_words} en words vs {src_words} root tokens): {txt}",
                        })

                    # Expansion check (> 3.2x Greek word count flags possible commentary expansion)
                    if src_words >= 6 and (tr_words / src_words) > 3.2:
                        findings.append({
                            "severity": "WARN",
                            "flavor": fl["short_code"],
                            "ref": f"{book.code} {ch}:{v}",
                            "check": "possible_over_expansion",
                            "detail": f"High expansion ({tr_words} en words vs {src_words} root tokens): {txt[:100]}",
                        })

                    # Hebraic flavor check: ensure 'Christ' wasn't left untranslated when Messiah is required
                    if fl["slug"] == "messianic-hebraic" and re.search(r"\bChrist\b", txt):
                        findings.append({
                            "severity": "WARN",
                            "flavor": fl["short_code"],
                            "ref": f"{book.code} {ch}:{v}",
                            "check": "glossary_drift",
                            "detail": f"'Christ' appeared instead of 'Messiah' in AIBH: {txt[:90]}",
                        })

    return {
        "book": book.code,
        "book_name": book.name,
        "model": model_id,
        "issue_count": len(findings),
        "findings": findings,
    }
