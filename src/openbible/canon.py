"""Canonical 66-book registry and alias normalizer across Greek, Hebrew, OSIS, USFM, and Scrollmapper."""

from __future__ import annotations
from dataclasses import dataclass
from typing import Dict, List, Tuple


@dataclass(frozen=True)
class BookMeta:
    number: int
    code: str        # 3-letter USFM code (e.g. GEN, MAT, PHP, PHM)
    osis: str        # OSIS code used by MorphHB (e.g. Gen, 1Sam, Phil, Phlm)
    name: str        # Standard modern English book name
    scrollmapper: str  # Scrollmapper CSV book label
    testament: str   # 'OT' or 'NT'


BOOKS: List[BookMeta] = [
    BookMeta(1, "GEN", "Gen", "Genesis", "Genesis", "OT"),
    BookMeta(2, "EXO", "Exod", "Exodus", "Exodus", "OT"),
    BookMeta(3, "LEV", "Lev", "Leviticus", "Leviticus", "OT"),
    BookMeta(4, "NUM", "Num", "Numbers", "Numbers", "OT"),
    BookMeta(5, "DEU", "Deut", "Deuteronomy", "Deuteronomy", "OT"),
    BookMeta(6, "JOS", "Josh", "Joshua", "Joshua", "OT"),
    BookMeta(7, "JDG", "Judg", "Judges", "Judges", "OT"),
    BookMeta(8, "RUT", "Ruth", "Ruth", "Ruth", "OT"),
    BookMeta(9, "1SA", "1Sam", "1 Samuel", "I Samuel", "OT"),
    BookMeta(10, "2SA", "2Sam", "2 Samuel", "II Samuel", "OT"),
    BookMeta(11, "1KI", "1Kgs", "1 Kings", "I Kings", "OT"),
    BookMeta(12, "2KI", "2Kgs", "2 Kings", "II Kings", "OT"),
    BookMeta(13, "1CH", "1Chr", "1 Chronicles", "I Chronicles", "OT"),
    BookMeta(14, "2CH", "2Chr", "2 Chronicles", "II Chronicles", "OT"),
    BookMeta(15, "EZR", "Ezra", "Ezra", "Ezra", "OT"),
    BookMeta(16, "NEH", "Neh", "Nehemiah", "Nehemiah", "OT"),
    BookMeta(17, "EST", "Esth", "Esther", "Esther", "OT"),
    BookMeta(18, "JOB", "Job", "Job", "Job", "OT"),
    BookMeta(19, "PSA", "Ps", "Psalms", "Psalms", "OT"),
    BookMeta(20, "PRO", "Prov", "Proverbs", "Proverbs", "OT"),
    BookMeta(21, "ECC", "Eccl", "Ecclesiastes", "Ecclesiastes", "OT"),
    BookMeta(22, "SNG", "Song", "Song of Songs", "Song of Solomon", "OT"),
    BookMeta(23, "ISA", "Isa", "Isaiah", "Isaiah", "OT"),
    BookMeta(24, "JER", "Jer", "Jeremiah", "Jeremiah", "OT"),
    BookMeta(25, "LAM", "Lam", "Lamentations", "Lamentations", "OT"),
    BookMeta(26, "EZK", "Ezek", "Ezekiel", "Ezekiel", "OT"),
    BookMeta(27, "DAN", "Dan", "Daniel", "Daniel", "OT"),
    BookMeta(28, "HOS", "Hos", "Hosea", "Hosea", "OT"),
    BookMeta(29, "JOL", "Joel", "Joel", "Joel", "OT"),
    BookMeta(30, "AMO", "Amos", "Amos", "Amos", "OT"),
    BookMeta(31, "OBA", "Obad", "Obadiah", "Obadiah", "OT"),
    BookMeta(32, "JON", "Jonah", "Jonah", "Jonah", "OT"),
    BookMeta(33, "MIC", "Mic", "Micah", "Micah", "OT"),
    BookMeta(34, "NAM", "Nah", "Nahum", "Nahum", "OT"),
    BookMeta(35, "HAB", "Hab", "Habakkuk", "Habakkuk", "OT"),
    BookMeta(36, "ZEP", "Zeph", "Zephaniah", "Zephaniah", "OT"),
    BookMeta(37, "HAG", "Hag", "Haggai", "Haggai", "OT"),
    BookMeta(38, "ZEC", "Zech", "Zechariah", "Zechariah", "OT"),
    BookMeta(39, "MAL", "Mal", "Malachi", "Malachi", "OT"),
    BookMeta(40, "MAT", "Matt", "Matthew", "Matthew", "NT"),
    BookMeta(41, "MRK", "Mark", "Mark", "Mark", "NT"),
    BookMeta(42, "LUK", "Luke", "Luke", "Luke", "NT"),
    BookMeta(43, "JHN", "John", "John", "John", "NT"),
    BookMeta(44, "ACT", "Acts", "Acts", "Acts", "NT"),
    BookMeta(45, "ROM", "Rom", "Romans", "Romans", "NT"),
    BookMeta(46, "1CO", "1Cor", "1 Corinthians", "I Corinthians", "NT"),
    BookMeta(47, "2CO", "2Cor", "2 Corinthians", "II Corinthians", "NT"),
    BookMeta(48, "GAL", "Gal", "Galatians", "Galatians", "NT"),
    BookMeta(49, "EPH", "Eph", "Ephesians", "Ephesians", "NT"),
    BookMeta(50, "PHP", "Phil", "Philippians", "Philippians", "NT"),
    BookMeta(51, "COL", "Col", "Colossians", "Colossians", "NT"),
    BookMeta(52, "1TH", "1Thess", "1 Thessalonians", "I Thessalonians", "NT"),
    BookMeta(53, "2TH", "2Thess", "2 Thessalonians", "II Thessalonians", "NT"),
    BookMeta(54, "1TI", "1Tim", "1 Timothy", "I Timothy", "NT"),
    BookMeta(55, "2TI", "2Tim", "2 Timothy", "II Timothy", "NT"),
    BookMeta(56, "TIT", "Titus", "Titus", "Titus", "NT"),
    BookMeta(57, "PHM", "Phlm", "Philemon", "Philemon", "NT"),
    BookMeta(58, "HEB", "Heb", "Hebrews", "Hebrews", "NT"),
    BookMeta(59, "JAS", "Jas", "James", "James", "NT"),
    BookMeta(60, "1PE", "1Pet", "1 Peter", "I Peter", "NT"),
    BookMeta(61, "2PE", "2Pet", "2 Peter", "II Peter", "NT"),
    BookMeta(62, "1JN", "1John", "1 John", "I John", "NT"),
    BookMeta(63, "2JN", "2John", "2 John", "II John", "NT"),
    BookMeta(64, "3JN", "3John", "3 John", "III John", "NT"),
    BookMeta(65, "JUD", "Jude", "Jude", "Jude", "NT"),
    BookMeta(66, "REV", "Rev", "Revelation", "Revelation of John", "NT"),
]

BY_NUMBER: Dict[int, BookMeta] = {b.number: b for b in BOOKS}
BY_CODE: Dict[str, BookMeta] = {b.code: b for b in BOOKS}

ALIAS_TO_NUMBER: Dict[str, int] = {}
for _b in BOOKS:
    for _key in (
        str(_b.number),
        _b.code,
        _b.osis,
        _b.name,
        _b.scrollmapper,
        _b.name.replace(" ", ""),
    ):
        ALIAS_TO_NUMBER[_key.strip().lower()] = _b.number

# Additional common aliases (eBible VPL, BSB TXT, Macula)
EXTRA_ALIASES: List[Tuple[str, int]] = [
    ("psalm", 19),
    ("song of solomon", 22),
    ("sol", 22),
    ("canticles", 22),
    ("ezek", 26),
    ("eze", 26),
    ("joel", 29),
    ("joe", 29),
    ("nahum", 34),
    ("nah", 34),
    ("mark", 41),
    ("mar", 41),
    ("john", 43),
    ("joh", 43),
    ("phil", 50),
    ("phi", 50),
    ("phlm", 57),
    ("jam", 59),
    ("1jn", 62),
    ("1jo", 62),
    ("2jn", 63),
    ("2jo", 63),
    ("3jn", 64),
    ("3jo", 64),
    ("revelation", 66),
]
for _alias, _num in EXTRA_ALIASES:
    ALIAS_TO_NUMBER[_alias] = _num


def resolve_book(identifier: str | int) -> BookMeta:
    """Resolve any book number, USFM code, OSIS ID, or English title to BookMeta."""
    if isinstance(identifier, int):
        if identifier in BY_NUMBER:
            return BY_NUMBER[identifier]
        raise KeyError(f"Unknown book number: {identifier}")
    key = str(identifier).strip().lower()
    if key in ALIAS_TO_NUMBER:
        return BY_NUMBER[ALIAS_TO_NUMBER[key]]
    raise KeyError(f"Unknown Bible book identifier: {identifier!r}")
