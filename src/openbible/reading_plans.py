"""Canonical 60-Plan Offline Bible Reading Plans Catalog for AIB (Web, iOS, and Android)."""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any, Dict, List, Sequence, Tuple

from .canon import BOOKS, BY_CODE

ALLOWED_PLAN_DURATIONS = {3, 5, 7, 10, 14, 21, 30, 40, 60, 90, 120, 180, 365}

FORBIDDEN_EXTERNAL_BIBLE_RE = re.compile(
    r"\b(ESV|NIV|KJV|NKJV|NASB|NLT|NABRE|NRSV|CSB|Crossway)\b"
)

PLAN_CATEGORIES: List[Dict[str, str]] = [
    {"id": "whole-bible", "label": "Whole Bible"},
    {"id": "new-testament", "label": "New Testament"},
    {"id": "wisdom", "label": "Wisdom & Psalms"},
    {"id": "old-testament", "label": "Old Testament"},
    {"id": "topical", "label": "Topical"},
    {"id": "seasonal", "label": "Seasonal & Story"},
]

ChapterPair = Tuple[str, int]

BOOK_CHAPTER_COUNTS: Dict[str, int] = {
    "GEN": 50, "EXO": 40, "LEV": 27, "NUM": 36, "DEU": 34,
    "JOS": 24, "JDG": 21, "RUT": 4, "1SA": 31, "2SA": 24,
    "1KI": 22, "2KI": 25, "1CH": 29, "2CH": 36, "EZR": 10,
    "NEH": 13, "EST": 10, "JOB": 42, "PSA": 150, "PRO": 31,
    "ECC": 12, "SNG": 8, "ISA": 66, "JER": 52, "LAM": 5,
    "EZK": 48, "DAN": 12, "HOS": 14, "JOL": 3, "AMO": 9,
    "OBA": 1, "JON": 4, "MIC": 7, "NAM": 3, "HAB": 3,
    "ZEP": 3, "HAG": 2, "ZEC": 14, "MAL": 4,
    "MAT": 28, "MRK": 16, "LUK": 24, "JHN": 21, "ACT": 28,
    "ROM": 16, "1CO": 16, "2CO": 13, "GAL": 6, "EPH": 6,
    "PHP": 4, "COL": 4, "1TH": 5, "2TH": 3, "1TI": 6,
    "2TI": 4, "TIT": 3, "PHM": 1, "HEB": 13, "JAS": 5,
    "1PE": 5, "2PE": 3, "1JN": 5, "2JN": 1, "3JN": 1,
    "JUD": 1, "REV": 22,
}


def _book_chapters(code: str, start: int = 1, end: int | None = None) -> List[ChapterPair]:
    max_ch = BOOK_CHAPTER_COUNTS[code]
    hi = max_ch if end is None else end
    if start < 1 or hi > max_ch or start > hi:
        raise ValueError(f"Invalid chapter range for {code}: {start}..{hi} (max {max_ch})")
    return [(code, ch) for ch in range(start, hi + 1)]


def _books_chapters(codes: Sequence[str]) -> List[ChapterPair]:
    out: List[ChapterPair] = []
    for c in codes:
        out.extend(_book_chapters(c))
    return out


def _distribute_even(items: Sequence[ChapterPair], total_days: int) -> List[List[ChapterPair]]:
    n = len(items)
    if n < total_days:
        raise ValueError(f"Cannot distribute {n} chapters across {total_days} non-empty days")
    base, rem = divmod(n, total_days)
    days: List[List[ChapterPair]] = []
    idx = 0
    for d in range(total_days):
        cnt = base + (1 if d < rem else 0)
        days.append(list(items[idx : idx + cnt]))
        idx += cnt
    return days


def _distribute_track_optional(items: Sequence[ChapterPair], total_days: int) -> List[List[ChapterPair]]:
    """Distribute items smoothly across total_days (allowing 0 items on some days when len(items) < total_days)."""
    n = len(items)
    days: List[List[ChapterPair]] = [[] for _ in range(total_days)]
    if n == 0:
        return days
    for i, item in enumerate(items):
        day_idx = (i * total_days) // n
        days[min(day_idx, total_days - 1)].append(item)
    return days


def _build_chronological_1189() -> List[ChapterPair]:
    """Return all 1,189 canonical chapters ordered along the historical timeline of Scripture."""
    seq: List[ChapterPair] = []
    used: set[ChapterPair] = set()

    def add(pairs: Sequence[ChapterPair]) -> None:
        for p in pairs:
            if p not in used:
                used.add(p)
                seq.append(p)

    # 1. Creation, Primeval History & Patriarchal Era (with Job)
    add(_book_chapters("GEN", 1, 11))
    add(_book_chapters("JOB", 1, 42))
    add(_book_chapters("GEN", 12, 50))

    # 2. Exodus, Sinai & Wilderness Wanderings (with Moses' Psalm 90)
    add(_book_chapters("EXO", 1, 40))
    add(_book_chapters("LEV", 1, 27))
    add(_book_chapters("NUM", 1, 14))
    add([("PSA", 90)])
    add(_book_chapters("NUM", 15, 36))
    add(_book_chapters("DEU", 1, 34))

    # 3. Conquest & Period of the Judges
    add(_book_chapters("JOS", 1, 24))
    add(_book_chapters("JDG", 1, 21))
    add(_book_chapters("RUT", 1, 4))

    # 4. Samuel, Saul & Young David (braided with David's fugitive Psalms)
    add(_book_chapters("1SA", 1, 18))
    add([("PSA", 11), ("PSA", 59)])
    add(_book_chapters("1SA", 19, 21))
    add([("PSA", 34), ("PSA", 56)])
    add(_book_chapters("1SA", 22, 23))
    add([("PSA", 52), ("PSA", 54), ("PSA", 57), ("PSA", 142), ("PSA", 63)])
    add(_book_chapters("1SA", 24, 31))

    # 5. United Monarchy: David's Reign & Psalms
    add(_book_chapters("1CH", 1, 9))
    add(_book_chapters("2SA", 1, 6))
    add(_book_chapters("1CH", 10, 16))
    add([("PSA", 18), ("PSA", 23), ("PSA", 24), ("PSA", 30), ("PSA", 101), ("PSA", 110)])
    add(_book_chapters("2SA", 7, 12))
    add([("PSA", 32), ("PSA", 51), ("PSA", 60)])
    add(_book_chapters("2SA", 13, 18))
    add([("PSA", 3), ("PSA", 4), ("PSA", 7), ("PSA", 22), ("PSA", 27), ("PSA", 40)])
    add(_book_chapters("2SA", 19, 24))
    add(_book_chapters("1CH", 17, 29))
    add(_book_chapters("PSA", 1, 41))
    add(_book_chapters("PSA", 52, 71))

    # 6. Solomon's Reign & Wisdom Literature
    add(_book_chapters("1KI", 1, 4))
    add(_book_chapters("2CH", 1, 1))
    add([("PSA", 72), ("PSA", 127)])
    add(_book_chapters("SNG", 1, 8))
    add(_book_chapters("PRO", 1, 29))
    add(_book_chapters("1KI", 5, 11))
    add(_book_chapters("2CH", 2, 9))
    add(_book_chapters("PRO", 30, 31))
    add(_book_chapters("ECC", 1, 12))

    # 7. Divided Kingdom & Pre-Exilic Prophets
    add(_book_chapters("1KI", 12, 22))
    add(_book_chapters("2CH", 10, 20))
    add(_book_chapters("2KI", 1, 14))
    add(_book_chapters("2CH", 21, 25))
    add(_book_chapters("OBA", 1, 1))
    add(_book_chapters("JOL", 1, 3))
    add(_book_chapters("JON", 1, 4))
    add(_book_chapters("AMO", 1, 9))
    add(_book_chapters("HOS", 1, 14))
    add(_book_chapters("2KI", 15, 17))
    add(_book_chapters("2CH", 26, 28))
    add(_book_chapters("ISA", 1, 39))
    add(_book_chapters("MIC", 1, 7))
    add(_book_chapters("2KI", 18, 20))
    add(_book_chapters("2CH", 29, 32))
    add(_book_chapters("ISA", 40, 66))
    add(_book_chapters("NAM", 1, 3))
    add(_book_chapters("2KI", 21, 23))
    add(_book_chapters("2CH", 33, 35))
    add(_book_chapters("ZEP", 1, 3))
    add(_book_chapters("HAB", 1, 3))
    add(_book_chapters("JER", 1, 52))
    add(_book_chapters("2KI", 24, 25))
    add(_book_chapters("2CH", 36, 36))
    add(_book_chapters("LAM", 1, 5))

    # 8. Babylonian Exile & Remaining Psalter
    add(_book_chapters("PSA", 42, 50))
    add(_book_chapters("PSA", 73, 89))
    add(_book_chapters("DAN", 1, 12))
    add(_book_chapters("EZK", 1, 48))
    add(_book_chapters("PSA", 91, 150))

    # 9. Post-Exilic Return & Restoration
    add(_book_chapters("EZR", 1, 6))
    add(_book_chapters("HAG", 1, 2))
    add(_book_chapters("ZEC", 1, 14))
    add(_book_chapters("EST", 1, 10))
    add(_book_chapters("EZR", 7, 10))
    add(_book_chapters("NEH", 1, 13))
    add(_book_chapters("MAL", 1, 4))

    # 10. Life of Jesus (Four Gospels)
    add(_book_chapters("JHN", 1, 1))
    add(_book_chapters("LUK", 1, 2))
    add(_book_chapters("MAT", 1, 2))
    add(_book_chapters("MRK", 1, 16))
    add(_book_chapters("MAT", 3, 28))
    add(_book_chapters("LUK", 3, 24))
    add(_book_chapters("JHN", 2, 21))

    # 11. Apostolic Church: Acts braided with Epistles in historical sequence
    add(_book_chapters("ACT", 1, 14))
    add(_book_chapters("JAS", 1, 5))
    add(_book_chapters("GAL", 1, 6))
    add(_book_chapters("ACT", 15, 18))
    add(_book_chapters("1TH", 1, 5))
    add(_book_chapters("2TH", 1, 3))
    add(_book_chapters("ACT", 19, 19))
    add(_book_chapters("1CO", 1, 16))
    add(_book_chapters("2CO", 1, 13))
    add(_book_chapters("ROM", 1, 16))
    add(_book_chapters("ACT", 20, 28))
    add(_book_chapters("COL", 1, 4))
    add(_book_chapters("PHM", 1, 1))
    add(_book_chapters("EPH", 1, 6))
    add(_book_chapters("PHP", 1, 4))
    add(_book_chapters("1TI", 1, 6))
    add(_book_chapters("TIT", 1, 3))
    add(_book_chapters("1PE", 1, 5))
    add(_book_chapters("HEB", 1, 13))
    add(_book_chapters("2TI", 1, 4))
    add(_book_chapters("2PE", 1, 3))
    add(_book_chapters("JUD", 1, 1))
    add(_book_chapters("1JN", 1, 5))
    add(_book_chapters("2JN", 1, 1))
    add(_book_chapters("3JN", 1, 1))
    add(_book_chapters("REV", 1, 22))

    all_canonical = [(b.code, ch) for b in BOOKS for ch in range(1, BOOK_CHAPTER_COUNTS[b.code] + 1)]
    if len(seq) != len(all_canonical) or set(seq) != set(all_canonical):
        missing = set(all_canonical) - set(seq)
        raise AssertionError(f"Chronological sequence mismatch: got {len(seq)}, missing={missing}")
    return seq


def _build_mcheyne_365() -> List[List[ChapterPair]]:
    """
    Build a 365-day four-track M'Cheyne schedule:
      - Track 1: Genesis -> 2 Chronicles (429 ch, OT part 1 once)
      - Track 2: Ezra -> Job + Proverbs -> Malachi (350 ch, OT part 2 once)
      - Track 3: Matthew -> Revelation + Psalms 1-150 (410 ch, NT pass 1 + Psalms pass 1)
      - Track 4: Psalms 1-150 + Matthew -> Revelation (410 ch, Psalms pass 2 + NT pass 2, offset so zero same-day overlap)
    """
    ot_part1 = _books_chapters([b.code for b in BOOKS if 1 <= b.number <= 14])
    ot_part2 = _books_chapters([b.code for b in BOOKS if 15 <= b.number <= 39 and b.code != "PSA"])
    nt_all = _books_chapters([b.code for b in BOOKS if b.testament == "NT"])
    psa_all = _book_chapters("PSA", 1, 150)

    t1 = _distribute_even(ot_part1, 365)
    t2 = _distribute_track_optional(ot_part2, 365)
    t3 = _distribute_even(nt_all + psa_all, 365)
    t4 = _distribute_even(psa_all + nt_all, 365)

    days: List[List[ChapterPair]] = []
    for d in range(365):
        combined: List[ChapterPair] = []
        seen: set[ChapterPair] = set()
        for item in (*t1[d], *t2[d], *t3[d], *t4[d]):
            if item not in seen:
                seen.add(item)
                combined.append(item)
        days.append(combined)
    return days


def _build_ot_nt_wisdom_365() -> List[List[ChapterPair]]:
    """Pair Old Testament narrative/prophets + New Testament + Psalms/Proverbs across 365 days."""
    ot_core = _books_chapters([b.code for b in BOOKS if b.testament == "OT" and b.code not in ("PSA", "PRO")])
    nt_all = _books_chapters([b.code for b in BOOKS if b.testament == "NT"])
    wisdom_ps_pr = _book_chapters("PSA", 1, 150) + _book_chapters("PRO", 1, 31)

    t_ot = _distribute_even(ot_core, 365)
    t_nt = _distribute_track_optional(nt_all, 365)
    t_ws = _distribute_track_optional(wisdom_ps_pr, 365)

    return [t_ot[d] + t_nt[d] + t_ws[d] for d in range(365)]


def _group_ranges_and_label(day_chapters: Sequence[ChapterPair]) -> Tuple[str, List[Dict[str, Any]]]:
    """Group contiguous (book_code, chapter) pairs into clean human labels and Android range objects."""
    ranges: List[Dict[str, Any]] = []
    labels: List[str] = []
    for code, ch in day_chapters:
        if ranges and ranges[-1]["bookCode"] == code and ranges[-1]["endChapter"] + 1 == ch:
            ranges[-1]["endChapter"] = ch
        else:
            ranges.append({"bookCode": code, "startChapter": ch, "endChapter": ch})

    for r in ranges:
        bname = BY_CODE[r["bookCode"]].name
        if r["startChapter"] == r["endChapter"]:
            labels.append(f"{bname} {r['startChapter']}")
        else:
            labels.append(f"{bname} {r['startChapter']}\u2013{r['endChapter']}")
    return ", ".join(labels), ranges


def _format_pace_label(total_chapters: int, total_days: int) -> Tuple[str, int]:
    avg_ch = total_chapters / max(1, total_days)
    est_min = max(3, int(round(avg_ch * 3.5)))
    lo = total_chapters // total_days
    hi = (total_chapters + total_days - 1) // total_days
    if lo == hi:
        ch_part = f"{lo} ch/day"
    else:
        ch_part = f"~{lo}\u2013{hi} ch/day"
    return f"{ch_part} \u00b7 ~{est_min} min", est_min


def generate_reading_plans_catalog() -> List[Dict[str, Any]]:
    """Generate and validate all 60 canonical offline Bible Reading Plans."""
    all_ot_codes = [b.code for b in BOOKS if b.testament == "OT"]
    all_nt_codes = [b.code for b in BOOKS if b.testament == "NT"]
    all_66_codes = [b.code for b in BOOKS]
    paul_codes = ["ROM", "1CO", "2CO", "GAL", "EPH", "PHP", "COL", "1TH", "2TH", "1TI", "2TI", "TIT", "PHM"]
    general_epistle_codes = ["HEB", "JAS", "1PE", "2PE", "1JN", "2JN", "3JN", "JUD"]
    minor_prophet_codes = [b.code for b in BOOKS if 28 <= b.number <= 39]
    major_prophet_codes = ["ISA", "JER", "LAM", "EZK", "DAN"]
    torah_codes = ["GEN", "EXO", "LEV", "NUM", "DEU"]
    wisdom_5_codes = ["JOB", "PSA", "PRO", "ECC", "SNG"]

    # Raw definitions: (id, title, subtitle, category, extra_tags, total_days, chapters_or_prebuilt_days)
    raw_specs: List[Tuple[str, str, str, str, str, int, Any]] = [
        # --- A. Whole-Bible Plans (7 plans) ---
        (
            "bible-canonical-365",
            "Canonical Bible in a Year",
            "Read straight through all 66 books from Genesis 1 to Revelation 22 in one year.",
            "whole-bible",
            "annual cover to cover full canon 365 year",
            365,
            _books_chapters(all_66_codes),
        ),
        (
            "bible-chronological-365",
            "Chronological Bible in a Year",
            "Experience all 1,189 chapters in historical sequence with Psalms, Prophets, and Epistles woven into the timeline.",
            "whole-bible",
            "chronological timeline historical order 365 year",
            365,
            _build_chronological_1189(),
        ),
        (
            "bible-mcheyne-365",
            "M'Cheyne Four-Track Plan",
            "Classic four-track daily rhythm reading the Old Testament once and the New Testament and Psalms twice in a year.",
            "whole-bible",
            "mccheyne mcheyne four track liturgical psalms twice 365 year",
            365,
            _build_mcheyne_365(),
        ),
        (
            "bible-ot-nt-wisdom-365",
            "OT, NT & Wisdom Daily",
            "Balanced year-long schedule pairing Old Testament chapters with New Testament, Psalms, and Proverbs.",
            "whole-bible",
            "blended variety old new testament psalms proverbs 365 year",
            365,
            _build_ot_nt_wisdom_365(),
        ),
        (
            "bible-180",
            "Whole Bible in 180 Days",
            "Complete six-month sweep from Genesis to Revelation at six to seven chapters a day.",
            "whole-bible",
            "six months half year cover to cover full bible 180",
            180,
            _books_chapters(all_66_codes),
        ),
        (
            "bible-120",
            "Whole Bible in 120 Days",
            "Four-month seasonal overview of the complete Old and New Testaments.",
            "whole-bible",
            "four months seasonal full bible 120",
            120,
            _books_chapters(all_66_codes),
        ),
        (
            "bible-90",
            "Bible in 90 Days Challenge",
            "High-immersion three-month panoramic read through all 66 books of Scripture.",
            "whole-bible",
            "ninety days challenge intensive panorama full bible 90",
            90,
            _books_chapters(all_66_codes),
        ),

        # --- B. New Testament & Gospels (17 plans) ---
        (
            "sermon-on-the-mount-3",
            "Sermon on the Mount",
            "Three focused days in Jesus' foundational Kingdom teaching in Matthew 5–7.",
            "new-testament",
            "jesus beatitudes kingdom ethics matthew 3 days",
            3,
            _book_chapters("MAT", 5, 7),
        ),
        (
            "beatitudes-james-5",
            "Faith in Action: Kingdom Ethics",
            "Pair the Sermon on the Mount with the practical wisdom of James and two gateway Psalms.",
            "new-testament",
            "ethics practical faith works beatitudes james matthew 5 days",
            5,
            [("PSA", 1)] + _book_chapters("MAT", 5, 7) + _book_chapters("JAS", 1, 5) + [("PSA", 15)],
        ),
        (
            "letters-grace-7",
            "Letters of Grace in 7 Days",
            "A one-week journey through Galatians, Ephesians, Philippians, Colossians, and Philemon.",
            "new-testament",
            "paul prison epistles grace freedom church 7 days week",
            7,
            _books_chapters(["GAL", "EPH", "PHP", "COL", "PHM"]),
        ),
        (
            "upper-room-passion-7",
            "Upper Room to Resurrection",
            "Walk with Jesus from the Last Supper discourse through the cross and empty tomb in John 13–21.",
            "new-testament",
            "jesus last supper farewell resurrection gospel john 7 days",
            7,
            _book_chapters("JHN", 13, 21),
        ),
        (
            "first-john-7",
            "1, 2 & 3 John: Light, Love & Truth",
            "One chapter a day through John's three letters on fellowship, love, and assurance.",
            "new-testament",
            "epistles love light assurance john 7 days",
            7,
            _books_chapters(["1JN", "2JN", "3JN"]),
        ),
        (
            "mark-14",
            "Gospel of Mark in 14 Days",
            "Read the earliest, fast-moving Gospel portrait of Jesus' ministry and passion across two weeks.",
            "new-testament",
            "gospel jesus miracles cross mark 14 days",
            14,
            _book_chapters("MRK", 1, 16),
        ),
        (
            "acts-14",
            "Acts of the Apostles in 14 Days",
            "Two chapters a day tracing Pentecost and the birth of the early church from Jerusalem to Rome.",
            "new-testament",
            "early church pentecost mission apostles luke acts 14 days",
            14,
            _book_chapters("ACT", 1, 28),
        ),
        (
            "romans-14",
            "Book of Romans in 14 Days",
            "Explore Paul's deepest exposition of righteousness, grace, Spirit-led life, and mercy.",
            "new-testament",
            "paul theology gospel justification grace romans 14 days",
            14,
            _book_chapters("ROM", 1, 16),
        ),
        (
            "general-epistles-14",
            "Hebrews & General Epistles",
            "Read Hebrews, James, 1–2 Peter, 1–3 John, and Jude across two structured weeks.",
            "new-testament",
            "catholic general epistles perseverance priesthood hebrews peter james jude 14 days",
            14,
            _books_chapters(general_epistle_codes),
        ),
        (
            "revelation-14",
            "Revelation in 14 Days",
            "Walk through the Apocalypse of John from the seven churches to the New Jerusalem.",
            "new-testament",
            "apocalypse prophecy hope new creation lamb revelation 14 days",
            14,
            _book_chapters("REV", 1, 22),
        ),
        (
            "john-21",
            "Gospel of John in 21 Days",
            "One chapter each day through the signs, dialogues, and 'I Am' declarations of John.",
            "new-testament",
            "gospel logos word signs jesus john 21 days",
            21,
            _book_chapters("JHN", 1, 21),
        ),
        (
            "gospels-30",
            "Gospels in 30 Days",
            "Walk through Matthew, Mark, Luke, and John in 30 daily readings.",
            "new-testament",
            "four gospels life of jesus christ month 30 days",
            30,
            _books_chapters(["MAT", "MRK", "LUK", "JHN"]),
        ),
        (
            "luke-acts-30",
            "Luke & Acts: The Two-Volume Story",
            "Read Luke's unified historical narrative from Jesus' birth to Paul's arrival in Rome.",
            "new-testament",
            "luke acts history jesus church two volume 30 days",
            30,
            _books_chapters(["LUK", "ACT"]),
        ),
        (
            "paul-epistles-30",
            "All 13 Letters of Paul in 30 Days",
            "Read every Pauline epistle from Romans to Philemon in one month.",
            "new-testament",
            "pauline letters epistles apostle paul theology 30 days",
            30,
            _books_chapters(paul_codes),
        ),
        (
            "nt-30",
            "New Testament in 30 Days",
            "One-month immersion across all 27 New Testament books.",
            "new-testament",
            "full new testament intensive month 30 days",
            30,
            _books_chapters(all_nt_codes),
        ),
        (
            "nt-60",
            "New Testament in 60 Days",
            "Steady two-month walk through all 260 chapters of the New Testament.",
            "new-testament",
            "full new testament two months 60 days",
            60,
            _books_chapters(all_nt_codes),
        ),
        (
            "nt-90",
            "New Testament in 90 Days",
            "Read the entire New Testament from Matthew to Revelation in 90 days.",
            "new-testament",
            "full new testament three months quarter 90 days",
            90,
            _books_chapters(all_nt_codes),
        ),

        # --- C. Psalms, Proverbs & Wisdom (9 plans) ---
        (
            "psalms-ascents-7",
            "Songs of Ascents",
            "Seven days in Psalms 120–134, the ancient pilgrim songs sung on the road up to Jerusalem.",
            "wisdom",
            "pilgrim worship peace trust psalms ascents 7 days",
            7,
            _book_chapters("PSA", 120, 134),
        ),
        (
            "ecclesiastes-7",
            "Ecclesiastes in 7 Days",
            "Examine time, work, mortality, and reverence before God across all 12 chapters of Ecclesiastes.",
            "wisdom",
            "meaning purpose philosophy solomon qoheleth ecclesiastes 7 days",
            7,
            _book_chapters("ECC", 1, 12),
        ),
        (
            "song-of-songs-7",
            "Song of Songs in 7 Days",
            "Read the Hebrew Bible's lyric poetry of love, devotion, and delight in one week.",
            "wisdom",
            "love poetry marriage romance solomon song 7 days",
            7,
            _book_chapters("SNG", 1, 8),
        ),
        (
            "wisdom-prophecy-14",
            "Wisdom, Kings & Prophecy in 14 Days",
            "Read Ecclesiastes, Daniel, and 1 Kings across two focused weeks.",
            "wisdom",
            "solomon exile prophecy kings wisdom daniel ecclesiastes 14 days",
            14,
            _books_chapters(["ECC", "DAN", "1KI"]),
        ),
        (
            "job-21",
            "Book of Job in 21 Days",
            "Two chapters a day through Job's lament, dialogues, and encounter with God in the whirlwind.",
            "wisdom",
            "suffering theodicy endurance whirlwind job 21 days",
            21,
            _book_chapters("JOB", 1, 42),
        ),
        (
            "proverbs-30",
            "Proverbs in 30 Days",
            "Daily practical wisdom on speech, character, work, friendship, and humility.",
            "wisdom",
            "daily wisdom character discernment solomon proverbs 30 days",
            30,
            _book_chapters("PRO", 1, 31),
        ),
        (
            "psalms-30",
            "All 150 Psalms in 30 Days",
            "Five Psalms a day—following the historic monthly Psalter rhythm of lament, thanksgiving, and praise.",
            "wisdom",
            "psalter prayer worship liturgy david psalms 30 days",
            30,
            _book_chapters("PSA", 1, 150),
        ),
        (
            "psalms-proverbs-60",
            "Psalms & Proverbs in 60 Days",
            "Unite Israel's prayer book and wisdom book across two balanced months.",
            "wisdom",
            "prayer wisdom devotional psalms proverbs 60 days",
            60,
            _books_chapters(["PSA", "PRO"]),
        ),
        (
            "wisdom-complete-90",
            "All 5 Wisdom Books in 90 Days",
            "Three months through Job, Psalms, Proverbs, Ecclesiastes, and Song of Songs.",
            "wisdom",
            "poetry ketuvim job psalms proverbs ecclesiastes song 90 days",
            90,
            _books_chapters(wisdom_5_codes),
        ),

        # --- D. Torah, History & Prophets (11 plans) ---
        (
            "jonah-nahum-3",
            "Nineveh: Mercy & Judgment",
            "Read Jonah and Nahum side by side across three days to see God's compassion and justice.",
            "old-testament",
            "minor prophets nineveh repentance justice jonah nahum 3 days",
            3,
            _books_chapters(["JON", "NAM"]),
        ),
        (
            "ruth-esther-7",
            "Ruth & Esther: Providence & Courage",
            "Two chapters a day through two narratives of loyalty, faithfulness, and deliverance.",
            "old-testament",
            "women of faith narrative providence courage ruth esther 7 days",
            7,
            _books_chapters(["RUT", "EST"]),
        ),
        (
            "exile-return-14",
            "Exile & Return: Daniel, Ezra, Nehemiah",
            "Follow Judah from captivity in Babylon to the rebuilding of Jerusalem's temple and walls.",
            "old-testament",
            "babylon persia restoration temple walls daniel ezra nehemiah 14 days",
            14,
            _books_chapters(["DAN", "EZR", "NEH"]),
        ),
        (
            "genesis-30",
            "Genesis in 30 Days",
            "Explore creation, the flood, and the covenant stories of Abraham, Sarah, Isaac, Jacob, and Joseph.",
            "old-testament",
            "beginnings creation patriarchs covenant abraham joseph genesis 30 days",
            30,
            _book_chapters("GEN", 1, 50),
        ),
        (
            "exodus-30",
            "Exodus in 30 Days",
            "Journey from slavery in Egypt through the Red Sea to Sinai and the dwelling presence of God.",
            "old-testament",
            "moses passover red sea ten commandments tabernacle exodus 30 days",
            30,
            _book_chapters("EXO", 1, 40),
        ),
        (
            "david-life-30",
            "The Life & Reign of David",
            "Trace David's anointing, trials, kingship, failures, and covenant promise across Samuel and Kings.",
            "old-testament",
            "king david biography samuel shepherd monarchy 30 days",
            30,
            _book_chapters("1SA", 16, 31) + _book_chapters("2SA", 1, 24) + _book_chapters("1KI", 1, 2),
        ),
        (
            "isaiah-30",
            "Isaiah in 30 Days",
            "Two chapters a day through Isaiah's visions of holiness, judgment, comfort, and new creation.",
            "old-testament",
            "prophet messiah suffering servant comfort isaiah 30 days",
            30,
            _book_chapters("ISA", 1, 66),
        ),
        (
            "minor-prophets-30",
            "The Twelve Minor Prophets",
            "Read the Book of the Twelve from Hosea to Malachi in 30 daily readings.",
            "old-testament",
            "book of the twelve prophets justice day of the lord hosea malachi 30 days",
            30,
            _books_chapters(minor_prophet_codes),
        ),
        (
            "torah-60",
            "The 5-Book Torah in 60 Days",
            "Read Genesis, Exodus, Leviticus, Numbers, and Deuteronomy across two months.",
            "old-testament",
            "pentateuch law of moses five books torah 60 days",
            60,
            _books_chapters(torah_codes),
        ),
        (
            "major-prophets-90",
            "Major Prophets in 90 Days",
            "Three months across Isaiah, Jeremiah, Lamentations, Ezekiel, and Daniel.",
            "old-testament",
            "prophets exile vision isaiah jeremiah lamentations ezekiel daniel 90 days",
            90,
            _books_chapters(major_prophet_codes),
        ),
        (
            "ot-180",
            "Complete Old Testament in 180 Days",
            "Six-month journey through all 39 Hebrew and Aramaic Old Testament books.",
            "old-testament",
            "tanakh hebrew bible full old testament six months 180 days",
            180,
            _books_chapters(all_ot_codes),
        ),

        # --- E. Topical & Life Seasons (10 plans) ---
        (
            "forgiveness-mercy-3",
            "Forgiveness & New Beginnings",
            "Six landmark chapters on confession, divine mercy, reconciliation, and grace.",
            "topical",
            "repentance confession mercy reconciliation grace forgiveness 3 days",
            3,
            [("PSA", 32), ("PSA", 51), ("PSA", 103), ("MAT", 18), ("LUK", 15), ("PHM", 1)],
        ),
        (
            "peace-in-anxiety-7",
            "Peace in Anxiety & Fear",
            "Fourteen chapters anchoring the heart in God's care amid worry, uncertainty, and sleeplessness.",
            "topical",
            "worry stress fear calm rest trust mental peace anxiety 7 days",
            7,
            [
                ("PSA", 23), ("PSA", 27), ("PSA", 46), ("PSA", 91), ("PSA", 121),
                ("ISA", 40), ("ISA", 43), ("MAT", 6), ("JHN", 14), ("ROM", 8),
                ("PHP", 4), ("COL", 3), ("1PE", 5), ("REV", 21),
            ],
        ),
        (
            "grief-and-hope-7",
            "Comfort in Grief & Suffering",
            "Honest biblical lament paired with resurrection hope for seasons of loss and sorrow.",
            "topical",
            "loss mourning sorrow lament healing resurrection hope grief 7 days",
            7,
            [
                ("PSA", 34), ("PSA", 42), ("PSA", 62), ("PSA", 130), ("LAM", 3),
                ("ISA", 61), ("JHN", 11), ("ROM", 8), ("2CO", 1), ("2CO", 4),
                ("2CO", 5), ("1TH", 4), ("REV", 21), ("REV", 22),
            ],
        ),
        (
            "courage-pressure-7",
            "Courage Under Pressure",
            "Stories and prayers of steadfast conviction when facing opposition or difficult callings.",
            "topical",
            "strength bravery endurance trials faith courage 7 days",
            7,
            [
                ("JOS", 1), ("1SA", 17), ("2CH", 20), ("EST", 4), ("PSA", 27),
                ("PSA", 118), ("ISA", 41), ("DAN", 3), ("DAN", 6), ("ACT", 4),
                ("2CO", 4), ("EPH", 6), ("2TI", 1), ("HEB", 11),
            ],
        ),
        (
            "gratitude-joy-7",
            "Gratitude & Unshakable Joy",
            "A week of praise Psalms and Paul's letter to the Philippians cultivating daily thanksgiving.",
            "topical",
            "thanksgiving praise rejoicing contentment joy gratitude 7 days",
            7,
            [
                ("PSA", 100), ("PSA", 103), ("PSA", 107), ("PSA", 136),
                ("PSA", 145), ("PSA", 146), ("PSA", 147), ("PSA", 148),
                ("PSA", 149), ("PSA", 150), ("PHP", 1), ("PHP", 2), ("PHP", 3), ("PHP", 4),
            ],
        ),
        (
            "love-marriage-7",
            "Love, Marriage & Relationships",
            "Fourteen chapters on covenant loyalty, kindness, humility, and self-giving love.",
            "topical",
            "marriage family friendship covenant relationships love 7 days",
            7,
            [
                ("GEN", 2), ("RUT", 1), ("RUT", 2), ("RUT", 3), ("RUT", 4),
                ("PRO", 31), ("SNG", 2), ("SNG", 8), ("1CO", 13), ("EPH", 4),
                ("EPH", 5), ("COL", 3), ("1PE", 3), ("1JN", 4),
            ],
        ),
        (
            "wisdom-decisions-10",
            "Wisdom for Work & Decisions",
            "Twenty chapters on integrity, vocation, stewardship, humility, and wise counsel.",
            "topical",
            "career calling work money guidance discernment decisions 10 days",
            10,
            [
                ("PRO", 1), ("PRO", 2), ("PRO", 3), ("PRO", 4), ("PRO", 8),
                ("PRO", 11), ("PRO", 15), ("PRO", 16), ("PRO", 22), ("PRO", 27),
                ("ECC", 3), ("ECC", 9), ("ECC", 12), ("PSA", 25), ("PSA", 90),
                ("MAT", 7), ("COL", 3), ("JAS", 1), ("JAS", 3), ("JAS", 4),
            ],
        ),
        (
            "justice-mercy-10",
            "Justice, Mercy & Compassion",
            "Trace God's heart for the poor, the stranger, the fatherless, and honest justice across Law, Prophets, and Gospels.",
            "topical",
            "compassion generosity poor oppressed ethics justice mercy 10 days",
            10,
            [
                ("DEU", 15), ("DEU", 24), ("PSA", 72), ("PSA", 82), ("PSA", 146),
                ("PRO", 31), ("ISA", 1), ("ISA", 58), ("JER", 22), ("AMO", 5),
                ("MIC", 6), ("ZEC", 7), ("MAT", 25), ("LUK", 4), ("LUK", 10),
                ("LUK", 16), ("JAS", 1), ("JAS", 2), ("1JN", 3), ("REV", 21),
            ],
        ),
        (
            "holy-spirit-10",
            "The Holy Spirit Across Scripture",
            "From Creation and Ezekiel's dry bones to Pentecost and life in the Spirit.",
            "topical",
            "spirit of god ruach pentecost fruit gifts holy spirit 10 days",
            10,
            [
                ("GEN", 1), ("NUM", 11), ("ISA", 11), ("ISA", 61), ("EZK", 36),
                ("EZK", 37), ("JOL", 2), ("JHN", 14), ("JHN", 15), ("JHN", 16),
                ("ACT", 1), ("ACT", 2), ("ACT", 8), ("ACT", 10), ("ROM", 8),
                ("1CO", 12), ("1CO", 14), ("GAL", 5), ("EPH", 4), ("REV", 22),
            ],
        ),
        (
            "school-of-prayer-14",
            "The School of Biblical Prayer",
            "Learn intercession, confession, adoration, and trust from eighteen great prayers of Scripture.",
            "topical",
            "intercession lords prayer devotion worship prayer 14 days",
            14,
            [
                ("GEN", 18), ("EXO", 33), ("1SA", 1), ("1SA", 2), ("1KI", 8),
                ("2CH", 20), ("NEH", 9), ("PSA", 51), ("PSA", 63), ("PSA", 86),
                ("DAN", 9), ("HAB", 3), ("MAT", 6), ("LUK", 11), ("LUK", 18),
                ("JHN", 17), ("EPH", 1), ("EPH", 3),
            ],
        ),

        # --- F. Jesus' Ministry, Redemptive Storyline & Seasonal (6 plans) ---
        (
            "easter-triduum-3",
            "Cross to Empty Tomb (3-Day Easter)",
            "Six chapters moving from Isaiah's Suffering Servant and Psalm 22 to Good Friday and Easter morning.",
            "seasonal",
            "good friday passion crucifixion resurrection easter 3 days",
            3,
            [("PSA", 22), ("ISA", 53), ("LUK", 22), ("LUK", 23), ("JHN", 19), ("JHN", 20)],
        ),
        (
            "holy-week-7",
            "Holy Week: Palm Sunday to Easter",
            "Walk day by day from the triumphal entry into Jerusalem to the risen Christ.",
            "seasonal",
            "palm sunday passion week easter resurrection 7 days",
            7,
            [
                ("ZEC", 9), ("MRK", 11), ("MRK", 12), ("MRK", 13), ("MRK", 14),
                ("MRK", 15), ("MRK", 16), ("JHN", 12), ("JHN", 13), ("JHN", 17),
                ("JHN", 18), ("JHN", 19), ("JHN", 20), ("1CO", 15),
            ],
        ),
        (
            "parables-of-jesus-14",
            "The Parables of Jesus",
            "Fourteen chapters showcasing Jesus' stories of the Kingdom, lost sheep, prodigal sons, and faithful stewards.",
            "seasonal",
            "stories kingdom teaching gospels parables jesus 14 days",
            14,
            [
                ("MAT", 13), ("MAT", 18), ("MAT", 20), ("MAT", 21), ("MAT", 22),
                ("MAT", 25), ("MRK", 4), ("LUK", 10), ("LUK", 12), ("LUK", 14),
                ("LUK", 15), ("LUK", 16), ("LUK", 18), ("LUK", 19),
            ],
        ),
        (
            "bible-storyline-14",
            "The Storyline of Scripture",
            "Twenty-eight turning-point chapters tracing one unified arc from Eden to New Jerusalem in two weeks.",
            "seasonal",
            "overview big picture redemptive history beginners storyline 14 days",
            14,
            [
                ("GEN", 1), ("GEN", 2), ("GEN", 3), ("GEN", 12), ("GEN", 15),
                ("EXO", 3), ("EXO", 12), ("EXO", 14), ("EXO", 19), ("EXO", 20),
                ("2SA", 7), ("1KI", 8), ("2KI", 17), ("2KI", 25), ("ISA", 53),
                ("EZK", 37), ("NEH", 8), ("LUK", 1), ("LUK", 2), ("LUK", 4),
                ("JHN", 1), ("LUK", 23), ("LUK", 24), ("ACT", 2), ("ROM", 8),
                ("EPH", 2), ("REV", 21), ("REV", 22),
            ],
        ),
        (
            "advent-incarnation-21",
            "Advent: Promise & Incarnation",
            "Three weeks of Messianic promise and Nativity chapters preparing for Christmas.",
            "seasonal",
            "christmas nativity messiah prophecy incarnation advent 21 days",
            21,
            [
                ("GEN", 3), ("GEN", 12), ("GEN", 49), ("NUM", 24), ("2SA", 7),
                ("PSA", 2), ("PSA", 72), ("ISA", 7), ("ISA", 9), ("ISA", 11),
                ("ISA", 40), ("ISA", 52), ("ISA", 53), ("ISA", 61), ("MIC", 5),
                ("MAL", 3), ("MAL", 4), ("LUK", 1), ("LUK", 2), ("MAT", 1),
                ("MAT", 2), ("JHN", 1), ("GAL", 4), ("PHP", 2),
            ],
        ),
        (
            "lent-journey-40",
            "40 Days Through the Wilderness to Easter",
            "Eighty chapters pairing Exodus, penitential Psalms, Isaiah's Servant Songs, and the Gospel of Luke.",
            "seasonal",
            "lent fasting repentance wilderness cross resurrection 40 days",
            40,
            (
                _book_chapters("EXO", 1, 20)
                + [
                    ("PSA", 6), ("PSA", 22), ("PSA", 25), ("PSA", 32), ("PSA", 38),
                    ("PSA", 40), ("PSA", 42), ("PSA", 51), ("PSA", 63), ("PSA", 69),
                    ("PSA", 86), ("PSA", 90), ("PSA", 102), ("PSA", 103), ("PSA", 116),
                    ("PSA", 118), ("PSA", 121), ("PSA", 130), ("PSA", 139), ("PSA", 143),
                ]
                + _book_chapters("ISA", 40, 55)
                + _book_chapters("LUK", 1, 24)
            ),
        ),
    ]

    if len(raw_specs) != 60:
        raise AssertionError(f"Expected 60 plans, got {len(raw_specs)}")

    featured_starter_order = {
        "gospels-30": 0,
        "nt-90": 1,
        "wisdom-prophecy-14": 2,
        "letters-grace-7": 3,
    }
    valid_cat_ids = {c["id"] for c in PLAN_CATEGORIES}
    cat_labels = {c["id"]: c["label"] for c in PLAN_CATEGORIES}
    seen_ids: set[str] = set()
    catalog: List[Dict[str, Any]] = []

    for raw_idx, (plan_id, title, subtitle, cat_id, extra_tags, total_days, payload) in enumerate(raw_specs):
        sort_order = featured_starter_order.get(plan_id, len(featured_starter_order) + raw_idx)
        if plan_id in seen_ids:
            raise AssertionError(f"Duplicate plan_id: {plan_id}")
        seen_ids.add(plan_id)
        if cat_id not in valid_cat_ids:
            raise AssertionError(f"Invalid category {cat_id!r} on {plan_id}")
        if total_days not in ALLOWED_PLAN_DURATIONS:
            raise AssertionError(f"Plan {plan_id} has non-standard duration {total_days}")

        if payload and isinstance(payload[0], list):
            days_chapters: List[List[ChapterPair]] = payload
        else:
            days_chapters = _distribute_even(payload, total_days)

        if len(days_chapters) != total_days:
            raise AssertionError(f"Plan {plan_id}: expected {total_days} days, got {len(days_chapters)}")

        total_chapters = 0
        included_book_codes: List[str] = []
        included_seen: set[str] = set()
        days_out: List[Dict[str, Any]] = []

        for day_idx, ch_list in enumerate(days_chapters, start=1):
            if not ch_list:
                raise AssertionError(f"Plan {plan_id} day {day_idx} is empty")
            if len(ch_list) != len(set(ch_list)):
                raise AssertionError(f"Plan {plan_id} day {day_idx} has duplicate same-day chapters: {ch_list}")
            for code, ch in ch_list:
                bmeta = BY_CODE[code]
                max_ch = BOOK_CHAPTER_COUNTS[code]
                if ch < 1 or ch > max_ch:
                    raise AssertionError(f"Invalid ref {code} {ch} in {plan_id} day {day_idx}")
                if code not in included_seen:
                    included_seen.add(code)
                    included_book_codes.append(code)
            total_chapters += len(ch_list)
            label, ranges = _group_ranges_and_label(ch_list)
            days_out.append(
                {
                    "day_number": day_idx,
                    "label": label,
                    "chapters": [{"book_code": code, "chapter": ch} for code, ch in ch_list],
                    "ranges": ranges,
                }
            )

        pace_label, est_min = _format_pace_label(total_chapters, total_days)
        book_names_tags = " ".join(BY_CODE[c].name for c in included_book_codes)
        full_tags = f"{cat_labels[cat_id]} {extra_tags} {book_names_tags} {' '.join(included_book_codes)}".strip()

        for text_field in (plan_id, title, subtitle, cat_labels[cat_id], full_tags):
            m = FORBIDDEN_EXTERNAL_BIBLE_RE.search(text_field)
            if m:
                raise AssertionError(f"Forbidden external Bible name {m.group(0)!r} in {plan_id}")

        catalog.append(
            {
                "id": plan_id,
                "title": title,
                "subtitle": subtitle,
                "category": cat_id,
                "category_label": cat_labels[cat_id],
                "tags": full_tags,
                "total_days": total_days,
                "total_chapters": total_chapters,
                "estimated_daily_minutes": est_min,
                "daily_pace_label": pace_label,
                "sort_order": sort_order,
                "days": days_out,
            }
        )

    catalog.sort(key=lambda item: item["sort_order"])
    for normalized_order, item in enumerate(catalog):
        item["sort_order"] = normalized_order

    return catalog


def export_reading_plans_json(output_path: Path) -> Dict[str, Any]:
    """Write canonical 60-plan catalog JSON for web & mobile SQLite builders."""
    plans = generate_reading_plans_catalog()
    output_path.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "version": 2,
        "categories": PLAN_CATEGORIES,
        "plan_count": len(plans),
        "plans": plans,
    }
    output_path.write_text(json.dumps(payload, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    return {
        "plan_count": len(plans),
        "total_day_rows": sum(len(p["days"]) for p in plans),
        "path": str(output_path),
    }
