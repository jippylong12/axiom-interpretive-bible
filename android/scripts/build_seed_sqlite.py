#!/usr/bin/env python3
"""Deterministic builder for android/app/src/main/assets/aib_seed.sqlite.

Reads web/public/data/site-bundle.json and web/public/data/books/*.json using
Python stdlib only and builds a reproducible read-only SQLite seed database
with FTS4 index and 4 offline reading plans.
"""

from __future__ import annotations

import json
import os
import pathlib
import re
import sqlite3
import tempfile
from typing import Any

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
DATA_DIR = REPO_ROOT / "web" / "public" / "data"
SITE_BUNDLE_PATH = DATA_DIR / "site-bundle.json"
BOOKS_DIR = DATA_DIR / "books"
OUTPUT_SQLITE_PATH = (
    REPO_ROOT / "android" / "app" / "src" / "main" / "assets" / "aib_seed.sqlite"
)

EXTERNAL_BIBLE_NAMES_RE = re.compile(
    r"\b(ESV|NIV|KJV|NKJV|NASB|NLT|NABRE|NRSV|CSB|Crossway)\b"
)


def _footnote_for_pericope(
    book_code: str, book_name: str, chapter: int, verse_start: int, verse_end: int
) -> str:
    if book_code == "JHN" and chapter in (7, 8):
        return (
            "The earliest and most reliable Greek manuscripts do not include John 7:53–8:11. "
            "Later manuscripts include it here or in other locations; it is retained in double "
            "brackets for transparency."
        )
    if book_code == "MRK" and chapter == 16 and verse_start == 9:
        return (
            "The earliest and most reliable Greek manuscripts end Mark at 16:8. "
            "Later manuscripts include verses 9–20 (and some include a shorter ending); "
            "they are retained in double brackets for transparency."
        )
    return (
        f"The earliest and most reliable manuscripts do not include "
        f"{book_name} {chapter}:{verse_start}–{verse_end}; later manuscripts include it, "
        f"so it is retained in double brackets for transparency."
    )


def _group_contiguous_refs(
    chunk: list[tuple[str, str, int]],
) -> tuple[str, list[dict[str, Any]]]:
    refs: list[dict[str, Any]] = []
    label_parts: list[str] = []
    for book_code, book_name, chapter in chunk:
        if (
            refs
            and refs[-1]["bookCode"] == book_code
            and refs[-1]["endChapter"] + 1 == chapter
        ):
            refs[-1]["endChapter"] = chapter
        else:
            refs.append(
                {
                    "bookCode": book_code,
                    "startChapter": chapter,
                    "endChapter": chapter,
                    "_bookName": book_name,
                }
            )

    clean_refs: list[dict[str, Any]] = []
    for ref in refs:
        bname = ref.pop("_bookName")
        s = ref["startChapter"]
        e = ref["endChapter"]
        if s == e:
            label_parts.append(f"{bname} {s}")
        else:
            label_parts.append(f"{bname} {s}–{e}")
        clean_refs.append(ref)

    return "; ".join(label_parts), clean_refs


def _distribute_chapters(
    ordered_chapters: list[tuple[str, str, int]], total_days: int
) -> list[tuple[int, str, str]]:
    total = len(ordered_chapters)
    base, extra = divmod(total, total_days)
    days: list[tuple[int, str, str]] = []
    cursor = 0
    for day_idx in range(total_days):
        count = base + (1 if day_idx < extra else 0)
        chunk = ordered_chapters[cursor : cursor + count]
        cursor += count
        label, refs = _group_contiguous_refs(chunk)
        days.append(
            (
                day_idx + 1,
                label,
                json.dumps(refs, separators=(",", ":"), ensure_ascii=False),
            )
        )
    assert cursor == total
    return days


def _build_reading_plans(
    books_by_code: dict[str, dict[str, Any]],
    available_chapters_aibm: dict[str, list[int]],
) -> tuple[list[tuple[str, str, str, int, int]], list[tuple[str, int, str, str]]]:
    def chapters_for(codes: list[str]) -> list[tuple[str, str, int]]:
        items: list[tuple[str, str, int]] = []
        for code in codes:
            book_name = books_by_code[code]["name"]
            for ch in available_chapters_aibm[code]:
                items.append((code, book_name, ch))
        return items

    nt_codes = [
        b["code"]
        for b in sorted(books_by_code.values(), key=lambda x: x["book_number"])
        if b["testament"] == "NT"
    ]
    ot_codes = ["PSA", "ECC", "DAN", "1KI"]

    specs = [
        (
            "gospels-30",
            "Gospels in 30 Days",
            "Walk through Matthew, Mark, Luke, and John in one month.",
            30,
            1,
            chapters_for(["MAT", "MRK", "LUK", "JHN"]),
        ),
        (
            "nt-90",
            "New Testament in 90 Days",
            "Read all 27 New Testament books from Matthew to Revelation in 90 daily readings.",
            90,
            2,
            chapters_for(nt_codes),
        ),
        (
            "wisdom-prophecy-14",
            "Wisdom, Kings & Prophecy in 14 Days",
            "Read Psalm 23, Ecclesiastes, Daniel, and 1 Kings across two weeks.",
            14,
            3,
            chapters_for(ot_codes),
        ),
        (
            "letters-grace-7",
            "Letters of Grace in 7 Days",
            "A one-week journey through Galatians, Ephesians, Philippians, Colossians, and Philemon.",
            7,
            4,
            chapters_for(["GAL", "EPH", "PHP", "COL", "PHM"]),
        ),
    ]

    plans: list[tuple[str, str, str, int, int]] = []
    plan_days: list[tuple[str, int, str, str]] = []
    for plan_id, title, subtitle, total_days, sort_order, ordered in specs:
        plans.append((plan_id, title, subtitle, total_days, sort_order))
        for day_num, label, readings_json in _distribute_chapters(ordered, total_days):
            plan_days.append((plan_id, day_num, label, readings_json))
    return plans, plan_days


def build_seed_sqlite(output_path: pathlib.Path = OUTPUT_SQLITE_PATH) -> dict[str, int]:
    site_bundle = json.loads(SITE_BUNDLE_PATH.read_text(encoding="utf-8"))
    flavors = site_bundle["flavors"]
    books = sorted(site_bundle["books"], key=lambda b: b["book_number"])
    books_by_code = {b["code"]: b for b in books}
    flavor_order = {f["slug"]: idx for idx, f in enumerate(flavors)}

    output_path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(
        dir=output_path.parent, prefix=".aib_seed_", suffix=".sqlite", delete=False
    ) as tmp:
        tmp_path = pathlib.Path(tmp.name)

    try:
        conn = sqlite3.connect(tmp_path)
        conn.execute("PRAGMA journal_mode = DELETE;")
        conn.execute("PRAGMA page_size = 4096;")
        cur = conn.cursor()

        cur.executescript(
            """
            CREATE TABLE editions (
                slug TEXT NOT NULL PRIMARY KEY,
                short_code TEXT NOT NULL,
                display_name TEXT NOT NULL,
                tradition_family TEXT NOT NULL,
                tagline TEXT NOT NULL,
                creed_summary TEXT NOT NULL,
                is_main INTEGER NOT NULL,
                sort_order INTEGER NOT NULL
            );

            CREATE TABLE books (
                book_number INTEGER NOT NULL PRIMARY KEY,
                code TEXT NOT NULL,
                name TEXT NOT NULL,
                testament TEXT NOT NULL,
                chapter_count INTEGER NOT NULL
            );

            CREATE TABLE edition_books (
                edition_slug TEXT NOT NULL,
                book_code TEXT NOT NULL,
                translated_chapters INTEGER NOT NULL,
                translated_verses INTEGER NOT NULL,
                is_complete INTEGER NOT NULL,
                PRIMARY KEY(edition_slug, book_code)
            );

            CREATE TABLE verses (
                id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
                edition_slug TEXT NOT NULL,
                book_number INTEGER NOT NULL,
                book_code TEXT NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                text TEXT NOT NULL
            );

            CREATE UNIQUE INDEX index_verses_edition_slug_book_code_chapter_verse
                ON verses(edition_slug, book_code, chapter, verse);

            CREATE TABLE bracketed_pericopes (
                book_code TEXT NOT NULL,
                chapter INTEGER NOT NULL,
                verse_start INTEGER NOT NULL,
                verse_end INTEGER NOT NULL,
                footnote_text TEXT NOT NULL,
                PRIMARY KEY(book_code, chapter, verse_start)
            );

            CREATE VIRTUAL TABLE verses_fts USING fts4(
                edition_slug,
                book_code,
                chapter,
                verse,
                text
            );

            CREATE TABLE reading_plans (
                id TEXT NOT NULL PRIMARY KEY,
                title TEXT NOT NULL,
                subtitle TEXT NOT NULL,
                total_days INTEGER NOT NULL,
                sort_order INTEGER NOT NULL
            );

            CREATE TABLE reading_plan_days (
                plan_id TEXT NOT NULL,
                day_number INTEGER NOT NULL,
                label TEXT NOT NULL,
                readings_json TEXT NOT NULL,
                PRIMARY KEY(plan_id, day_number)
            );
            """
        )

        edition_rows = [
            (
                f["slug"],
                f["short_code"],
                f["display_name"],
                f["tradition_family"],
                f["tagline"],
                f["creed_summary"],
                1 if (f.get("active_focus") or f["short_code"] == "AIBM") else 0,
                idx,
            )
            for idx, f in enumerate(flavors)
        ]
        cur.executemany(
            """
            INSERT INTO editions(
                slug, short_code, display_name, tradition_family,
                tagline, creed_summary, is_main, sort_order
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """,
            edition_rows,
        )

        book_rows = [
            (
                int(b["book_number"]),
                b["code"],
                b["name"],
                b["testament"],
                int(b["chapter_count"]),
            )
            for b in books
        ]
        cur.executemany(
            """
            INSERT INTO books(book_number, code, name, testament, chapter_count)
            VALUES (?, ?, ?, ?, ?)
            """,
            book_rows,
        )

        edition_book_rows: list[tuple[str, str, int, int, int]] = []
        verse_rows: list[tuple[str, int, str, int, int, str]] = []
        pericope_rows: list[tuple[str, int, int, int, str]] = []
        available_chapters_aibm: dict[str, list[int]] = {}

        for b in books:
            code = b["code"]
            book_number = int(b["book_number"])
            book_name = b["name"]
            total_chapters = int(b["chapter_count"])
            book_path = BOOKS_DIR / f"{code}.json"
            book_json = json.loads(book_path.read_text(encoding="utf-8"))

            for bp in book_json.get("bracketed_pericopes", []):
                ch = int(bp["chapter"])
                vs = int(bp["verse_start"])
                ve = int(bp["verse_end"])
                pericope_rows.append(
                    (
                        code,
                        ch,
                        vs,
                        ve,
                        _footnote_for_pericope(code, book_name, ch, vs, ve),
                    )
                )

            chapters_by_num = sorted(
                book_json["chapters"].items(), key=lambda item: int(item[0])
            )
            flavor_chapters: dict[str, set[int]] = {}
            flavor_verses: dict[str, int] = {}

            for ch_str, ch_obj in chapters_by_num:
                ch_num = int(ch_str)
                flavors_map = ch_obj.get("flavors", {})
                for fl_slug in sorted(
                    flavors_map.keys(), key=lambda s: flavor_order.get(s, 999)
                ):
                    verses_map = flavors_map[fl_slug]
                    if not verses_map:
                        continue
                    flavor_chapters.setdefault(fl_slug, set()).add(ch_num)
                    flavor_verses[fl_slug] = flavor_verses.get(fl_slug, 0) + len(
                        verses_map
                    )
                    for v_str, v_text in sorted(
                        verses_map.items(), key=lambda item: int(item[0])
                    ):
                        verse_rows.append(
                            (
                                fl_slug,
                                book_number,
                                code,
                                ch_num,
                                int(v_str),
                                str(v_text),
                            )
                        )

            if "clear-modern" in flavor_chapters:
                available_chapters_aibm[code] = sorted(flavor_chapters["clear-modern"])

            for fl_slug in sorted(
                flavor_chapters.keys(), key=lambda s: flavor_order.get(s, 999)
            ):
                ch_count = len(flavor_chapters[fl_slug])
                v_count = flavor_verses[fl_slug]
                is_comp = 1 if ch_count >= total_chapters else 0
                edition_book_rows.append((fl_slug, code, ch_count, v_count, is_comp))

        cur.executemany(
            """
            INSERT INTO edition_books(
                edition_slug, book_code, translated_chapters, translated_verses, is_complete
            ) VALUES (?, ?, ?, ?, ?)
            """,
            edition_book_rows,
        )
        cur.executemany(
            """
            INSERT INTO verses(
                edition_slug, book_number, book_code, chapter, verse, text
            ) VALUES (?, ?, ?, ?, ?, ?)
            """,
            verse_rows,
        )
        cur.executemany(
            """
            INSERT INTO bracketed_pericopes(
                book_code, chapter, verse_start, verse_end, footnote_text
            ) VALUES (?, ?, ?, ?, ?)
            """,
            pericope_rows,
        )
        cur.execute(
            """
            INSERT INTO verses_fts(docid, edition_slug, book_code, chapter, verse, text)
            SELECT id, edition_slug, book_code, chapter, verse, text
            FROM verses
            ORDER BY id
            """
        )

        plans, plan_days = _build_reading_plans(books_by_code, available_chapters_aibm)
        cur.executemany(
            """
            INSERT INTO reading_plans(id, title, subtitle, total_days, sort_order)
            VALUES (?, ?, ?, ?, ?)
            """,
            plans,
        )
        cur.executemany(
            """
            INSERT INTO reading_plan_days(plan_id, day_number, label, readings_json)
            VALUES (?, ?, ?, ?)
            """,
            plan_days,
        )

        # Validate invariants before committing
        ed_count = cur.execute("SELECT COUNT(*) FROM editions").fetchone()[0]
        main_count = cur.execute(
            "SELECT COUNT(*) FROM editions WHERE is_main = 1"
        ).fetchone()[0]
        bk_count = cur.execute("SELECT COUNT(*) FROM books").fetchone()[0]
        aibm_verses = cur.execute(
            "SELECT COUNT(*) FROM verses WHERE edition_slug = 'clear-modern'"
        ).fetchone()[0]
        all_verses = cur.execute("SELECT COUNT(*) FROM verses").fetchone()[0]
        fts_count = cur.execute("SELECT COUNT(*) FROM verses_fts").fetchone()[0]
        plan_count = cur.execute("SELECT COUNT(*) FROM reading_plans").fetchone()[0]
        plan_day_count = cur.execute(
            "SELECT COUNT(*) FROM reading_plan_days"
        ).fetchone()[0]

        assert ed_count == 6, f"Expected 6 editions, got {ed_count}"
        assert main_count == 1, f"Expected 1 main edition, got {main_count}"
        assert bk_count >= 30, f"Expected >= 30 books, got {bk_count}"
        assert aibm_verses >= 9300, f"Expected >= 9300 AIBM verses, got {aibm_verses}"
        assert fts_count == all_verses, f"FTS mismatch: {fts_count} != {all_verses}"
        assert plan_count == 4, f"Expected 4 reading plans, got {plan_count}"

        # Verify every plan reading chapter exists in AIBM verses
        for plan_id, day_num, label, readings_json in plan_days:
            for ref in json.loads(readings_json):
                for ch in range(ref["startChapter"], ref["endChapter"] + 1):
                    found = cur.execute(
                        """
                        SELECT 1 FROM verses
                        WHERE edition_slug = 'clear-modern'
                          AND book_code = ? AND chapter = ?
                        LIMIT 1
                        """,
                        (ref["bookCode"], ch),
                    ).fetchone()
                    assert found is not None, (
                        f"Missing chapter {ref['bookCode']} {ch} in plan {plan_id} day {day_num}"
                    )

        # Verify zero external Bible version names in any text column
        for table, cols in [
            (
                "editions",
                ["slug", "short_code", "display_name", "tradition_family", "tagline", "creed_summary"],
            ),
            ("books", ["code", "name"]),
            ("verses", ["text"]),
            ("bracketed_pericopes", ["footnote_text"]),
            ("reading_plans", ["id", "title", "subtitle"]),
            ("reading_plan_days", ["label"]),
        ]:
            for col in cols:
                for (val,) in cur.execute(f"SELECT {col} FROM {table}"):
                    match = EXTERNAL_BIBLE_NAMES_RE.search(str(val))
                    assert match is None, (
                        f"External Bible version name {match.group(0)!r} found in {table}.{col}"
                    )

        conn.commit()
        conn.close()
        os.chmod(tmp_path, 0o644)
        tmp_path.replace(output_path)

        return {
            "editions": ed_count,
            "books": bk_count,
            "aibm_verses": aibm_verses,
            "all_verses": all_verses,
            "fts_rows": fts_count,
            "pericopes": len(pericope_rows),
            "reading_plans": plan_count,
            "reading_plan_days": plan_day_count,
        }
    finally:
        if tmp_path.exists():
            tmp_path.unlink()


if __name__ == "__main__":
    summary = build_seed_sqlite()
    print(json.dumps(summary, indent=2))
