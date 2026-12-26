#!/usr/bin/env python3
"""Deterministic builder for the read-only offline aib_seed.sqlite database.

Reads web/public/data/site-bundle.json and web/public/data/books/*.json using
Python 3 stdlib only, and writes:
  ios/Packages/AIBCore/Sources/AIBCore/Resources/aib_seed.sqlite
"""

from __future__ import annotations

import json
import pathlib
import re
import sqlite3
import sys

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
DATA_DIR = REPO_ROOT / "web" / "public" / "data"
SITE_BUNDLE_PATH = DATA_DIR / "site-bundle.json"
BOOKS_DIR = DATA_DIR / "books"
OUTPUT_SQLITE_PATH = (
    REPO_ROOT
    / "ios"
    / "Packages"
    / "AIBCore"
    / "Sources"
    / "AIBCore"
    / "Resources"
    / "aib_seed.sqlite"
)

PREFERRED_EDITION_ORDER = [
    "clear-modern",
    "anchor-literal",
    "patristic-byzantine",
    "catholic-literary",
    "messianic-hebraic",
    "plain-global",
]

FORBIDDEN_EXTERNAL_NAMES_RE = re.compile(
    r"\b(ESV|NIV|KJV|NKJV|NASB|NLT|NABRE|NRSV|CSB|Crossway)\b"
)


def format_bracket_footnote(verse_start: int, verse_end: int) -> str:
    if verse_start == verse_end:
        return (
            f"Earliest extant Greek manuscripts omit verse {verse_start}; "
            "double brackets mark traditional manuscript readings retained for historical continuity."
        )
    return (
        f"Earliest extant Greek manuscripts omit verses {verse_start}\u2013{verse_end}; "
        "double brackets mark traditional manuscript readings retained for historical continuity."
    )


def format_day_label(
    readings: list[tuple[str, int]], book_names: dict[str, str]
) -> str:
    """Build a concise human-readable label like 'Matthew 1–3' or 'Matthew 28, Mark 1–2'."""
    if not readings:
        return ""
    groups: list[tuple[str, list[int]]] = []
    for code, ch in readings:
        if groups and groups[-1][0] == code:
            groups[-1][1].append(ch)
        else:
            groups.append((code, [ch]))

    parts: list[str] = []
    for code, chapters in groups:
        name = book_names[code]
        if len(chapters) == 1:
            parts.append(f"{name} {chapters[0]}")
        else:
            parts.append(f"{name} {chapters[0]}\u2013{chapters[-1]}")
    return ", ".join(parts)


def distribute_chapters(
    chapters: list[tuple[str, int]], total_days: int
) -> list[list[tuple[str, int]]]:
    """Distribute chapters evenly across total_days preserving order."""
    n = len(chapters)
    base, rem = divmod(n, total_days)
    days: list[list[tuple[str, int]]] = []
    idx = 0
    for day_idx in range(total_days):
        count = base + (1 if day_idx < rem else 0)
        days.append(chapters[idx : idx + count])
        idx += count
    assert idx == n, f"Expected to distribute {n} chapters, distributed {idx}"
    return days


def build_reading_plans(
    books_by_code: dict[str, dict], nt_books_ordered: list[dict]
) -> tuple[list[tuple], list[tuple]]:
    book_names = {code: b["name"] for code, b in books_by_code.items()}

    def chapters_for(codes: list[str]) -> list[tuple[str, int]]:
        result: list[tuple[str, int]] = []
        for code in codes:
            count = int(books_by_code[code]["chapter_count"])
            for ch in range(1, count + 1):
                result.append((code, ch))
        return result

    plan_specs = [
        (
            "gospels-30",
            "Gospels in 30 Days",
            "Walk through Matthew, Mark, Luke, and John in 30 daily readings.",
            30,
            0,
            chapters_for(["MAT", "MRK", "LUK", "JHN"]),
        ),
        (
            "nt-90",
            "New Testament in 90 Days",
            "Read the entire New Testament from Matthew to Revelation in 90 days.",
            90,
            1,
            chapters_for([b["code"] for b in nt_books_ordered]),
        ),
        (
            "wisdom-prophecy-14",
            "Wisdom & Prophecy: Ecclesiastes & Daniel in 14 Days",
            "Explore Ecclesiastes and Daniel together across two focused weeks.",
            14,
            2,
            chapters_for(["ECC", "DAN"]),
        ),
        (
            "letters-grace-7",
            "Letters of Grace in 7 Days",
            "Read Galatians, Ephesians, Philippians, and Colossians in one week.",
            7,
            3,
            chapters_for(["GAL", "EPH", "PHP", "COL"]),
        ),
    ]

    plan_rows: list[tuple] = []
    day_rows: list[tuple] = []

    for plan_id, title, subtitle, total_days, sort_order, all_chapters in plan_specs:
        plan_rows.append((plan_id, title, subtitle, total_days, sort_order))
        distributed = distribute_chapters(all_chapters, total_days)
        for day_num, day_chapters in enumerate(distributed, start=1):
            label = format_day_label(day_chapters, book_names)
            readings_payload = [
                {"book_code": code, "chapter": ch} for code, ch in day_chapters
            ]
            day_rows.append(
                (
                    plan_id,
                    day_num,
                    label,
                    json.dumps(readings_payload, separators=(",", ":")),
                )
            )

    return plan_rows, day_rows


def build_seed_sqlite() -> dict[str, int]:
    if not SITE_BUNDLE_PATH.exists():
        raise FileNotFoundError(f"Missing {SITE_BUNDLE_PATH}")

    bundle = json.loads(SITE_BUNDLE_PATH.read_text(encoding="utf-8"))
    flavors = bundle["flavors"]
    books = sorted(bundle["books"], key=lambda b: int(b["book_number"]))
    books_by_code = {b["code"]: b for b in books}

    # Sort editions with clear-modern (AIBM) first, then canonical preview order.
    order_index = {slug: i for i, slug in enumerate(PREFERRED_EDITION_ORDER)}
    sorted_flavors = sorted(
        flavors,
        key=lambda f: (order_index.get(f["slug"], 999), f["slug"]),
    )
    edition_sort_map = {f["slug"]: idx for idx, f in enumerate(sorted_flavors)}

    OUTPUT_SQLITE_PATH.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = OUTPUT_SQLITE_PATH.with_suffix(".sqlite.tmp")
    if tmp_path.exists():
        tmp_path.unlink()

    conn = sqlite3.connect(str(tmp_path))
    try:
        conn.execute("PRAGMA page_size = 4096;")
        conn.execute("PRAGMA journal_mode = MEMORY;")
        conn.execute("PRAGMA synchronous = OFF;")

        conn.executescript(
            """
            CREATE TABLE editions (
                slug TEXT PRIMARY KEY,
                short_code TEXT NOT NULL,
                display_name TEXT NOT NULL,
                tradition_family TEXT NOT NULL,
                tagline TEXT NOT NULL,
                creed_summary TEXT NOT NULL,
                is_main INTEGER NOT NULL,
                sort_order INTEGER NOT NULL
            );

            CREATE TABLE books (
                book_number INTEGER PRIMARY KEY,
                code TEXT UNIQUE NOT NULL,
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
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                edition_slug TEXT NOT NULL,
                book_number INTEGER NOT NULL,
                book_code TEXT NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                text TEXT NOT NULL,
                UNIQUE(edition_slug, book_code, chapter, verse)
            );

            CREATE INDEX idx_verses_lookup
                ON verses(edition_slug, book_code, chapter, verse);

            CREATE TABLE bracketed_pericopes (
                book_code TEXT NOT NULL,
                chapter INTEGER NOT NULL,
                verse_start INTEGER NOT NULL,
                verse_end INTEGER NOT NULL,
                footnote_text TEXT NOT NULL,
                PRIMARY KEY(book_code, chapter, verse_start)
            );

            CREATE VIRTUAL TABLE verses_fts USING fts5(
                edition_slug UNINDEXED,
                book_code UNINDEXED,
                chapter UNINDEXED,
                verse UNINDEXED,
                text,
                tokenize='unicode61 remove_diacritics 2'
            );

            CREATE TABLE reading_plans (
                id TEXT PRIMARY KEY,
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

        # 1. Insert editions
        edition_rows = []
        for idx, f in enumerate(sorted_flavors):
            slug = f["slug"]
            is_main = 1 if slug == "clear-modern" else 0
            edition_rows.append(
                (
                    slug,
                    f["short_code"],
                    f["display_name"],
                    f["tradition_family"],
                    f["tagline"],
                    f["creed_summary"],
                    is_main,
                    idx,
                )
            )
        conn.executemany(
            """
            INSERT INTO editions (
                slug, short_code, display_name, tradition_family,
                tagline, creed_summary, is_main, sort_order
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """,
            edition_rows,
        )

        # 2. Insert books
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
        conn.executemany(
            """
            INSERT INTO books (book_number, code, name, testament, chapter_count)
            VALUES (?, ?, ?, ?, ?)
            """,
            book_rows,
        )

        # 3. Load book JSON files -> verses, edition_books, bracketed_pericopes
        # Collect verses sorted deterministically by (edition_sort_order, book_number, chapter, verse)
        all_verses: list[tuple[int, int, str, str, int, int, str]] = []
        edition_book_stats: dict[tuple[str, str], tuple[set[int], int]] = {}
        pericope_rows: list[tuple[str, int, int, int, str]] = []

        for b in books:
            code = b["code"]
            book_number = int(b["book_number"])
            book_path = BOOKS_DIR / f"{code}.json"
            if not book_path.exists():
                raise FileNotFoundError(f"Missing book JSON: {book_path}")
            book_data = json.loads(book_path.read_text(encoding="utf-8"))

            for bp in book_data.get("bracketed_pericopes", []):
                ch = int(bp["chapter"])
                vs = int(bp["verse_start"])
                ve = int(bp["verse_end"])
                pericope_rows.append(
                    (code, ch, vs, ve, format_bracket_footnote(vs, ve))
                )

            chapters_dict = book_data.get("chapters", {})
            for ch_str, ch_obj in chapters_dict.items():
                ch_num = int(ch_str)
                flavors_map = ch_obj.get("flavors", {})
                for ed_slug, verses_map in flavors_map.items():
                    if ed_slug not in edition_sort_map:
                        continue
                    ed_order = edition_sort_map[ed_slug]
                    stat_key = (ed_slug, code)
                    if stat_key not in edition_book_stats:
                        edition_book_stats[stat_key] = (set(), 0)
                    ch_set, v_count = edition_book_stats[stat_key]
                    if verses_map:
                        ch_set.add(ch_num)
                    for v_str, v_text in verses_map.items():
                        v_num = int(v_str)
                        all_verses.append(
                            (ed_order, book_number, ed_slug, code, ch_num, v_num, v_text)
                        )
                        v_count += 1
                    edition_book_stats[stat_key] = (ch_set, v_count)

        all_verses.sort(key=lambda r: (r[0], r[1], r[4], r[5]))

        verse_insert_rows = [
            (ed_slug, book_number, code, ch_num, v_num, v_text)
            for _, book_number, ed_slug, code, ch_num, v_num, v_text in all_verses
        ]
        conn.executemany(
            """
            INSERT INTO verses (edition_slug, book_number, book_code, chapter, verse, text)
            VALUES (?, ?, ?, ?, ?, ?)
            """,
            verse_insert_rows,
        )

        # Populate edition_books for every (edition, book) pair that has verses
        edition_book_rows = []
        for f in sorted_flavors:
            ed_slug = f["slug"]
            for b in books:
                code = b["code"]
                ch_set, v_count = edition_book_stats.get((ed_slug, code), (set(), 0))
                if v_count == 0:
                    continue
                translated_chapters = len(ch_set)
                is_complete = 1 if translated_chapters >= int(b["chapter_count"]) else 0
                edition_book_rows.append(
                    (ed_slug, code, translated_chapters, v_count, is_complete)
                )
        conn.executemany(
            """
            INSERT INTO edition_books (
                edition_slug, book_code, translated_chapters, translated_verses, is_complete
            ) VALUES (?, ?, ?, ?, ?)
            """,
            edition_book_rows,
        )

        # Insert bracketed_pericopes
        pericope_rows.sort(key=lambda r: (r[0], r[1], r[2]))
        conn.executemany(
            """
            INSERT INTO bracketed_pericopes (
                book_code, chapter, verse_start, verse_end, footnote_text
            ) VALUES (?, ?, ?, ?, ?)
            """,
            pericope_rows,
        )

        # Populate FTS5 index from verses
        conn.execute(
            """
            INSERT INTO verses_fts (edition_slug, book_code, chapter, verse, text)
            SELECT edition_slug, book_code, chapter, verse, text
            FROM verses
            ORDER BY id ASC
            """
        )

        # 4. Seed 4 offline reading plans
        nt_books_ordered = [b for b in books if b["testament"] == "NT"]
        plan_rows, day_rows = build_reading_plans(books_by_code, nt_books_ordered)
        conn.executemany(
            """
            INSERT INTO reading_plans (id, title, subtitle, total_days, sort_order)
            VALUES (?, ?, ?, ?, ?)
            """,
            plan_rows,
        )
        conn.executemany(
            """
            INSERT INTO reading_plan_days (plan_id, day_number, label, readings_json)
            VALUES (?, ?, ?, ?)
            """,
            day_rows,
        )

        # Verify zero external Bible version names in all text tables
        text_checks = [
            ("editions", "SELECT display_name, tradition_family, tagline, creed_summary FROM editions"),
            ("bracketed_pericopes", "SELECT footnote_text FROM bracketed_pericopes"),
            ("reading_plans", "SELECT title, subtitle FROM reading_plans"),
            ("verses", "SELECT text FROM verses"),
        ]
        for table_name, sql in text_checks:
            for row in conn.execute(sql):
                for cell in row:
                    if cell and FORBIDDEN_EXTERNAL_NAMES_RE.search(str(cell)):
                        raise ValueError(
                            f"Forbidden external Bible version name found in {table_name}: {cell[:120]}"
                        )

        conn.commit()
        conn.execute("PRAGMA journal_mode = DELETE;")
        conn.execute("ANALYZE;")
        conn.execute("VACUUM;")

        # Gather summary stats
        editions_count = conn.execute("SELECT COUNT(*) FROM editions").fetchone()[0]
        books_count = conn.execute("SELECT COUNT(*) FROM books").fetchone()[0]
        aibm_verses = conn.execute(
            "SELECT COUNT(*) FROM verses WHERE edition_slug = 'clear-modern'"
        ).fetchone()[0]
        total_verses = conn.execute("SELECT COUNT(*) FROM verses").fetchone()[0]
        fts_rows = conn.execute("SELECT COUNT(*) FROM verses_fts").fetchone()[0]
        plans_count = conn.execute("SELECT COUNT(*) FROM reading_plans").fetchone()[0]
        plan_days_count = conn.execute(
            "SELECT COUNT(*) FROM reading_plan_days"
        ).fetchone()[0]
        pericopes_count = conn.execute(
            "SELECT COUNT(*) FROM bracketed_pericopes"
        ).fetchone()[0]
        assert books_count == 66, f"Expected 66 books, got {books_count}"
        assert aibm_verses >= 31000, f"Expected >= 31000 AIBM verses, got {aibm_verses}"
    finally:
        conn.close()

    tmp_path.replace(OUTPUT_SQLITE_PATH)

    return {
        "editions": editions_count,
        "books": books_count,
        "aibm_verses": aibm_verses,
        "total_verses": total_verses,
        "fts_rows": fts_rows,
        "plans": plans_count,
        "plan_days": plan_days_count,
        "pericopes": pericopes_count,
    }


def main() -> int:
    stats = build_seed_sqlite()
    size_kb = OUTPUT_SQLITE_PATH.stat().st_size / 1024.0
    print(
        f"Built {OUTPUT_SQLITE_PATH.relative_to(REPO_ROOT)} ({size_kb:.1f} KB): "
        f"editions={stats['editions']}, books={stats['books']}, "
        f"aibm_verses={stats['aibm_verses']}, total_verses={stats['total_verses']}, "
        f"fts_rows={stats['fts_rows']}, plans={stats['plans']} "
        f"({stats['plan_days']} days), pericopes={stats['pericopes']}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
