"""Read-only live Crossway ESV API (v3) passage fetcher for human personal study in localhost browser.

Strict API v3 Guidelines Compliance:
1. Zero AI Access: Never imported or called by `pipeline.py`, `creeds.py`, or any AI model/evaluator.
2. Zero Local Storage: No database persistence and no local caching of ESV text.
3. Half-Book / 500-Verse Cap: Requests 1 chapter at a time (excepting single-chapter books per API v3 rules,
   and capping 2-chapter books like Haggai 2 to <50% of the book's total verses).
4. Full Crossway copyright attribution & link to ESV.org displayed whenever the column is shown.
"""

from __future__ import annotations
import os
import re
from typing import Dict

import httpx

from .canon import BookMeta

ESV_API_URL = "https://api.esv.org/v3/passage/text/"


def is_esv_configured() -> bool:
    return bool((os.environ.get("ESV_API_KEY") or "").strip())


def clear_esv_cache() -> None:
    """No-op kept for caller compatibility; zero local storage is retained."""
    return None


def build_esv_passage_query(
    book: BookMeta,
    chapter: int,
    chapter_count: int,
    max_verse: int,
    book_total_verses: int = 1000,
    min_verse: int = 1,
) -> str:
    """Format canonical passage range within Crossway API v3 limits."""
    name = "Song of Solomon" if book.code == "SNG" else book.name
    if chapter_count == 1:
        # API v3 explicitly excepts single-chapter books
        return f"{name} {min_verse}-{max_verse}"
    # Enforce <= 500 verses and <= half of book for multi-chapter books (e.g. Haggai ch 2 has 23/38 verses)
    max_span = min(500, max(1, book_total_verses // 2))
    allowed_max = min(max_verse, min_verse + max_span - 1)
    return f"{name} {chapter}:{min_verse}-{allowed_max}"


def parse_esv_numbered_passage(raw_text: str) -> Dict[int, str]:
    """Split Crossway `[1] Verse one... [2] Verse two...` text into {verse_num: clean_text}."""
    cleaned = re.sub(r"\(ESV\)\s*$", "", raw_text.strip())
    parts = re.split(r"\[(\d+)\]", cleaned)
    verses: Dict[int, str] = {}
    for i in range(1, len(parts) - 1, 2):
        v_num = int(parts[i])
        v_txt = re.sub(r"\s+", " ", parts[i + 1]).strip()
        if v_txt:
            verses[v_num] = v_txt
    return verses


def fetch_esv_chapter_live(
    book: BookMeta,
    chapter: int,
    chapter_count: int,
    max_verse: int,
    book_total_verses: int = 1000,
    min_verse: int = 1,
) -> Dict[int, str]:
    """Fetch one chapter or pericope of ESV live on-demand for human browser display only (zero storage)."""
    token = (os.environ.get("ESV_API_KEY") or "").strip()
    if not token:
        return {}

    q = build_esv_passage_query(book, chapter, chapter_count, max_verse, book_total_verses, min_verse=min_verse)
    resp = httpx.get(
        ESV_API_URL,
        headers={"Authorization": f"Token {token}"},
        params={
            "q": q,
            "include-passage-references": "false",
            "include-verse-numbers": "true",
            "include-first-verse-numbers": "true",
            "include-footnotes": "false",
            "include-footnote-body": "false",
            "include-headings": "false",
            "include-short-copyright": "false",
            "indent-poetry": "false",
            "indent-paragraphs": "0",
        },
        timeout=10.0,
    )
    resp.raise_for_status()
    payload = resp.json()
    passages = payload.get("passages") or []
    if not passages:
        return {}
    return parse_esv_numbered_passage(passages[0])
