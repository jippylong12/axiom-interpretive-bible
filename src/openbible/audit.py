"""Automated pre- and post-batching gotcha auditor for translated Bible books."""

from __future__ import annotations
import json
import re
from typing import Any, Dict, List, Optional

from .canon import resolve_book
from .db import get_conn
from .pipeline import ACTIVE_DEFAULT_FLAVOR, fetch_effective_source_verses_for_book

BANNED_ARCHAISMS = re.compile(
    r"\b(unto|brethren|wherefore|aught|thou|thee|thy|thine|hath|doth|saith|verily|begotten)\b",
    re.IGNORECASE,
)
LEAKED_MARKUP = re.compile(r"(\[V\d+\]|\[PARAGRAPH|\[\d+\]|\*\s|Footnote:)", re.IGNORECASE)
SELF_CORRECTION_GLITCH = re.compile(
    r"(\bedit\s*[:—-]|\bno,\s*wait\b|\bwait\s*[:—]\s*no\b|,\s*(?:buy|bit)\s+(?:only|will|not|I|we|he|she|they|you)\b|\bcorridor-free\b|\butilities-free\b)",
    re.IGNORECASE,
)


def audit_translated_book(
    book_id: str | int,
    model_id: str = "gemini-4-carbon",
    lang: str = "en",
    flavors_filter: Optional[List[str]] = None,
    persist: bool = True,
    mark_status: Optional[str] = None,
    agent_notes: Optional[str] = None,
    axioms_adjusted: Optional[str] = None,
) -> Dict[str, Any]:
    """Scan translated chapters/flavors of a book and persist results into `book_audits`."""
    book = resolve_book(book_id)
    findings: List[Dict[str, Any]] = []
    per_flavor_stats: List[Dict[str, Any]] = []

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT slug, short_code, source_edition_nt, source_edition_ot FROM flavors ORDER BY sort_order")
            all_flavors = cur.fetchall()
            if flavors_filter:
                flavors = [f for f in all_flavors if f["slug"] in flavors_filter]
            else:
                # Audit any flavor that has at least 1 translated verse in this book (or AIBM if none yet)
                cur.execute(
                    """
                    SELECT DISTINCT flavor_slug
                    FROM v_latest_translations
                    WHERE book_number = %s AND model_id = %s AND target_language_code = %s
                    """,
                    (book.number, model_id, lang),
                )
                present_slugs = {r["flavor_slug"] for r in cur.fetchall()}
                target_set = present_slugs or {ACTIVE_DEFAULT_FLAVOR}
                flavors = [f for f in all_flavors if f["slug"] in target_set]

            for fl in flavors:
                ed = fl["source_edition_nt"] if book.testament == "NT" else fl["source_edition_ot"]
                src_rows = fetch_effective_source_verses_for_book(cur, ed, book)

                cur.execute(
                    """
                    SELECT chapter, verse, translated_text, creed_score, on_topic_prob
                    FROM v_latest_translations
                    WHERE book_number = %s AND flavor_slug = %s AND model_id = %s AND target_language_code = %s
                    ORDER BY chapter, verse
                    """,
                    (book.number, fl["slug"], model_id, lang),
                )
                tr_rows = {(r["chapter"], r["verse"]): r for r in cur.fetchall()}

                fl_findings: List[Dict[str, Any]] = []
                missing = [f"{c}:{v}" for (c, v) in sorted(src_rows) if (c, v) not in tr_rows]
                if missing:
                    item = {
                        "severity": "ERROR",
                        "flavor": fl["short_code"],
                        "check": "missing_verses",
                        "detail": f"Missing {len(missing)} verse(s): {', '.join(missing[:8])}",
                    }
                    findings.append(item)
                    fl_findings.append(item)

                prev_ended_sentence = True
                for (ch, v), row in sorted(tr_rows.items()):
                    txt = row["translated_text"]
                    src_txt = src_rows.get((ch, v), "")
                    src_words = max(1, len(src_txt.split()))
                    tr_words = len(txt.split())

                    lead_alpha = txt.lstrip("\"'“‘([ ")
                    if lead_alpha and lead_alpha[0].islower() and (v == 1 or prev_ended_sentence):
                        item = {
                            "severity": "WARN",
                            "flavor": fl["short_code"],
                            "ref": f"{book.code} {ch}:{v}",
                            "check": "lowercase_sentence_start",
                            "detail": f"Lowercase start after sentence boundary: {txt[:100]}",
                        }
                        findings.append(item)
                        fl_findings.append(item)
                    r_trimmed = txt.rstrip()
                    if r_trimmed.endswith(("'", "’")):
                        prev_ended_sentence = False
                    else:
                        prev_ended_sentence = r_trimmed.rstrip("\"”)] ").endswith((".", "!", "?"))

                    arch_matches = [
                        m.group(0) for m in BANNED_ARCHAISMS.finditer(txt)
                        if m.group(0).lower() != "begotten"
                    ]
                    if arch_matches:
                        item = {
                            "severity": "WARN",
                            "flavor": fl["short_code"],
                            "ref": f"{book.code} {ch}:{v}",
                            "check": "archaism_leak",
                            "detail": f"Found banned archaic word(s) {arch_matches}: {txt[:90]}",
                        }
                        findings.append(item)
                        fl_findings.append(item)

                    if LEAKED_MARKUP.search(txt):
                        item = {
                            "severity": "ERROR",
                            "flavor": fl["short_code"],
                            "ref": f"{book.code} {ch}:{v}",
                            "check": "markup_leak",
                            "detail": f"Leaked prompt marker or bracket: {txt[:90]}",
                        }
                        findings.append(item)
                        fl_findings.append(item)

                    glitch_match = SELF_CORRECTION_GLITCH.search(txt)
                    if glitch_match:
                        item = {
                            "severity": "ERROR",
                            "flavor": fl["short_code"],
                            "ref": f"{book.code} {ch}:{v}",
                            "check": "self_correction_or_typo_leak",
                            "detail": f"Mid-sentence glitch/typo {glitch_match.group(0)!r}: {txt[:100]}",
                        }
                        findings.append(item)
                        fl_findings.append(item)

                    creed_sc = row.get("creed_score")
                    if creed_sc is not None and float(creed_sc) < 1.0:
                        item = {
                            "severity": "WARN",
                            "flavor": fl["short_code"],
                            "ref": f"{book.code} {ch}:{v}",
                            "check": "low_creed_rubric_score",
                            "detail": f"Low Decision-2 creed score ({float(creed_sc):.3f}/3.0): {txt[:100]}",
                        }
                        findings.append(item)
                        fl_findings.append(item)

                    topic_sc = row.get("on_topic_prob")
                    if topic_sc is not None and float(topic_sc) < 0.03:
                        item = {
                            "severity": "WARN",
                            "flavor": fl["short_code"],
                            "ref": f"{book.code} {ch}:{v}",
                            "check": "low_on_topic_prob",
                            "detail": f"Very low Decision-2 on-topic probability ({float(topic_sc):.3f}): {txt[:100]}",
                        }
                        findings.append(item)
                        fl_findings.append(item)

                    if src_words >= 8 and (tr_words / src_words) < 0.45:
                        item = {
                            "severity": "WARN",
                            "flavor": fl["short_code"],
                            "ref": f"{book.code} {ch}:{v}",
                            "check": "possible_dropped_clause",
                            "detail": f"Short output ({tr_words} en words vs {src_words} root tokens): {txt}",
                        }
                        findings.append(item)
                        fl_findings.append(item)

                    max_exp_ratio = 4.3 if book.testament == "OT" else 3.2
                    if src_words >= 6 and (tr_words / src_words) > max_exp_ratio:
                        item = {
                            "severity": "WARN",
                            "flavor": fl["short_code"],
                            "ref": f"{book.code} {ch}:{v}",
                            "check": "possible_over_expansion",
                            "detail": f"High expansion ({tr_words} en words vs {src_words} root tokens): {txt[:100]}",
                        }
                        findings.append(item)
                        fl_findings.append(item)

                    if fl["slug"] == "messianic-hebraic" and re.search(r"\bChrist\b", txt):
                        item = {
                            "severity": "WARN",
                            "flavor": fl["short_code"],
                            "ref": f"{book.code} {ch}:{v}",
                            "check": "glossary_drift",
                            "detail": f"'Christ' appeared instead of 'Messiah' in AIBH: {txt[:90]}",
                        }
                        findings.append(item)
                        fl_findings.append(item)

                if persist and len(tr_rows) > 0:
                    has_err = any(x["severity"] == "ERROR" for x in fl_findings)
                    status = mark_status or ("needs_fix" if has_err else "auto_checked")
                    cur.execute(
                        """
                        INSERT INTO book_audits (
                            book_number, flavor_slug, model_id, target_language_code,
                            audit_status, verses_expected, verses_translated,
                            automated_issues, findings_json, agent_notes, axioms_adjusted, audited_at
                        ) VALUES (
                            %s, %s, %s, %s,
                            %s, %s, %s,
                            %s, %s::jsonb, %s, %s, NOW()
                        )
                        ON CONFLICT (book_number, flavor_slug, model_id, target_language_code) DO UPDATE SET
                            audit_status = CASE
                                WHEN %s::varchar IS NOT NULL THEN %s::varchar
                                WHEN EXCLUDED.audit_status = 'needs_fix' THEN 'needs_fix'
                                WHEN book_audits.audit_status IN ('agent_reviewed', 'human_approved') THEN book_audits.audit_status
                                ELSE EXCLUDED.audit_status
                            END,
                            verses_expected = EXCLUDED.verses_expected,
                            verses_translated = EXCLUDED.verses_translated,
                            automated_issues = EXCLUDED.automated_issues,
                            findings_json = EXCLUDED.findings_json,
                            agent_notes = COALESCE(%s, book_audits.agent_notes),
                            axioms_adjusted = COALESCE(%s, book_audits.axioms_adjusted),
                            audited_at = NOW()
                        """,
                        (
                            book.number, fl["slug"], model_id, lang,
                            status, len(src_rows), len(tr_rows),
                            len(fl_findings), json.dumps(fl_findings, ensure_ascii=False),
                            agent_notes, axioms_adjusted,
                            mark_status, mark_status, agent_notes, axioms_adjusted,
                        ),
                    )
                per_flavor_stats.append({
                    "flavor": fl["short_code"],
                    "verses_expected": len(src_rows),
                    "verses_translated": len(tr_rows),
                    "issues": len(fl_findings),
                })

        if persist:
            conn.commit()

    return {
        "book": book.code,
        "book_name": book.name,
        "model": model_id,
        "issue_count": len(findings),
        "per_flavor": per_flavor_stats,
        "findings": findings,
    }
