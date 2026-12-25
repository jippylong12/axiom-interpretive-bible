"""66-Book Greek & Hebrew Versification Catalog and SRGNT-to-English Clause/Verse Aligner."""

from __future__ import annotations
import xml.etree.ElementTree as ET
import zipfile
from typing import Any, Dict, List, Tuple

from .canon import BY_CODE, BY_NUMBER, resolve_book
from .db import PROJECT_ROOT, get_conn

RAW_DIR = PROJECT_ROOT / "data" / "raw"

# 9 exact adjacent clause-boundary shifts where critical Greek (SRGNT) places a phrase
# on the neighboring verse compared to standard English Bibles (ESV / BSB / KJV / NIV).
# Format: (book_code, chapter, from_verse, to_verse, direction: 'tail_to_next' | 'head_to_prev', exact_greek_phrase)
NT_CLAUSE_SPLITS: List[Tuple[str, int, int, int, str, str]] = [
    ("ROM", 7, 10, 9, "head_to_prev", "ἐγὼ δὲ ἀπέθανον,"),
    ("2CO", 10, 4, 5, "tail_to_next", "λογισμοὺς καθαιροῦντες,"),
    ("GAL", 2, 19, 20, "tail_to_next", "Χριστῷ συνεσταύρωμαι·"),
    ("EPH", 1, 10, 11, "tail_to_next", "ἐν αὐτῷ,"),
    ("EPH", 2, 14, 15, "tail_to_next", "τὴν ἔχθραν ἐν τῇ σαρκὶ αὐτοῦ,"),
    ("PHP", 2, 7, 8, "tail_to_next", "Καὶ σχήματι εὑρεθεὶς ὡς ἄνθρωπος,"),
    ("1TH", 2, 7, 6, "head_to_prev", "δυνάμενοι ἐν βάρει εἶναι, ὡς Χριστοῦ ἀπόστολοι."),
    ("1JN", 2, 14, 13, "head_to_prev", "Ἔγραψα ὑμῖν, παιδία, ὅτι ἐγνώκατε τὸν Πατέρα."),
    ("REV", 2, 28, 27, "head_to_prev", "ὡς κἀγὼ εἴληφα παρὰ τοῦ πατρός μου,"),
]


def _reindex_verse_tokens(cur, edition: str, book_num: int, ch: int, verse: int) -> None:
    cur.execute(
        """
        SELECT id FROM source_tokens
        WHERE edition_code = %s AND book_number = %s AND chapter = %s AND verse = %s
        ORDER BY token_index, id
        """,
        (edition, book_num, ch, verse),
    )
    ids = [r["id"] for r in cur.fetchall()]
    for idx, tok_id in enumerate(ids, start=1):
        cur.execute("UPDATE source_tokens SET token_index = %s WHERE id = %s", (idx + 1000, tok_id))
    for idx, tok_id in enumerate(ids, start=1):
        cur.execute("UPDATE source_tokens SET token_index = %s WHERE id = %s", (idx, tok_id))


def _strip_anchored_phrase(raw_text: str, phrase: str, anchor: str) -> str | None:
    """Remove `phrase` strictly from the start ('head') or end ('tail') of `raw_text`."""
    stripped = raw_text.strip()
    if anchor == "tail" and stripped.endswith(phrase):
        return stripped[: -len(phrase)].strip()
    if anchor == "head" and stripped.startswith(phrase):
        return stripped[len(phrase) :].strip()
    return None


def _upsert_alignment(
    cur,
    testament: str,
    edition_code: str,
    alignment_type: str,
    book_number: int,
    source_ref: str,
    english_ref: str,
    applied: bool,
    notes: str,
) -> None:
    cur.execute(
        """
        INSERT INTO versification_alignments (
            testament, edition_code, alignment_type, book_number, source_ref, english_ref, applied_to_source, notes
        )
        VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
        ON CONFLICT (edition_code, alignment_type, source_ref, english_ref) DO UPDATE SET
            applied_to_source = EXCLUDED.applied_to_source,
            notes = EXCLUDED.notes
        """,
        (testament, edition_code, alignment_type, book_number, source_ref, english_ref, applied, notes),
    )


def apply_and_catalog_versification() -> Dict[str, int]:
    """
    1. Align SRGNT NT verse/clause splits (Acts 19:41, 2 Cor 13:13-14, 3 John 14, Rev 12:17,
       Gal 2:19-20, Rom 7:9-10, Phil 2:7-8, etc.) to match standard English verse boundaries.
    2. Catalog all NT critical-text verse omissions (e.g. Matt 17:21, Acts 8:37, Rom 16:24).
    3. Catalog all OT Hebrew WLC -> English versification shifts from MorphHB VerseMap.xml.
    """
    nt_aligned = 0
    nt_omissions = 0
    ot_mapped = 0

    with get_conn() as conn:
        with conn.cursor() as cur:
            # --- A. 4 NT Verse-Number Renumberings / Splits in SRGNT ---
            # 1) Acts 19:40 -> split tail 'Καὶ ταῦτα εἰπὼν, ἀπέλυσεν τὴν ἐκκλησίαν.' into 19:41
            act_num = BY_CODE["ACT"].number
            tail_41 = "Καὶ ταῦτα εἰπὼν, ἀπέλυσεν τὴν ἐκκλησίαν."
            cur.execute(
                "SELECT raw_text FROM source_verses WHERE edition_code='SRGNT' AND book_number=%s AND chapter=19 AND verse=41",
                (act_num,),
            )
            act_41_exists = cur.fetchone() is not None
            act_applied = act_41_exists
            if not act_41_exists:
                cur.execute(
                    "SELECT raw_text FROM source_verses WHERE edition_code='SRGNT' AND book_number=%s AND chapter=19 AND verse=40",
                    (act_num,),
                )
                r40 = cur.fetchone()
                new_40 = _strip_anchored_phrase(r40["raw_text"], tail_41, "tail") if r40 else None
                if new_40:
                    cur.execute(
                        "UPDATE source_verses SET raw_text=%s WHERE edition_code='SRGNT' AND book_number=%s AND chapter=19 AND verse=40",
                        (new_40, act_num),
                    )
                    cur.execute(
                        "INSERT INTO source_verses (edition_code, book_number, chapter, verse, raw_text, paragraph_break) VALUES ('SRGNT', %s, 19, 41, %s, FALSE)",
                        (act_num, tail_41),
                    )
                    cur.execute(
                        """
                        SELECT id FROM source_tokens
                        WHERE edition_code='SRGNT' AND book_number=%s AND chapter=19 AND verse=40
                        ORDER BY token_index DESC LIMIT 6
                        """,
                        (act_num,),
                    )
                    move_ids = [x["id"] for x in cur.fetchall()]
                    cur.execute("UPDATE source_tokens SET verse=41 WHERE id = ANY(%s)", (move_ids,))
                    _reindex_verse_tokens(cur, "SRGNT", act_num, 19, 40)
                    _reindex_verse_tokens(cur, "SRGNT", act_num, 19, 41)
                    act_applied = True
            _upsert_alignment(
                cur,
                "NT",
                "SRGNT",
                "nt_verse_renumber",
                act_num,
                "ACT 19:40b",
                "ACT 19:41",
                act_applied,
                "Split closing 6 Greek words of 19:40 into 19:41 to match English versification.",
            )
            if act_applied:
                nt_aligned += 1

            # 2) 2 Corinthians 13:12-13 -> 13:12, 13:13, 13:14
            co2_num = BY_CODE["2CO"].number
            v13_part = "Ἀσπάζονται ὑμᾶς οἱ ἅγιοι πάντες."
            cur.execute(
                "SELECT raw_text FROM source_verses WHERE edition_code='SRGNT' AND book_number=%s AND chapter=13 AND verse=14",
                (co2_num,),
            )
            co2_14_exists = cur.fetchone() is not None
            co2_applied = co2_14_exists
            if not co2_14_exists:
                cur.execute(
                    "SELECT verse, raw_text FROM source_verses WHERE edition_code='SRGNT' AND book_number=%s AND chapter=13 AND verse IN (12, 13) ORDER BY verse",
                    (co2_num,),
                )
                vrows = {x["verse"]: x["raw_text"] for x in cur.fetchall()}
                new_12 = _strip_anchored_phrase(vrows[12], v13_part, "tail") if (12 in vrows and 13 in vrows) else None
                if new_12:
                    cur.execute(
                        "UPDATE source_verses SET verse=14 WHERE edition_code='SRGNT' AND book_number=%s AND chapter=13 AND verse=13",
                        (co2_num,),
                    )
                    cur.execute(
                        "UPDATE source_tokens SET verse=14 WHERE edition_code='SRGNT' AND book_number=%s AND chapter=13 AND verse=13",
                        (co2_num,),
                    )
                    cur.execute(
                        "UPDATE source_verses SET raw_text=%s WHERE edition_code='SRGNT' AND book_number=%s AND chapter=13 AND verse=12",
                        (new_12, co2_num),
                    )
                    cur.execute(
                        "INSERT INTO source_verses (edition_code, book_number, chapter, verse, raw_text, paragraph_break) VALUES ('SRGNT', %s, 13, 13, %s, FALSE)",
                        (co2_num, v13_part),
                    )
                    cur.execute(
                        """
                        SELECT id FROM source_tokens
                        WHERE edition_code='SRGNT' AND book_number=%s AND chapter=13 AND verse=12
                        ORDER BY token_index DESC LIMIT 5
                        """,
                        (co2_num,),
                    )
                    move_ids = [x["id"] for x in cur.fetchall()]
                    cur.execute("UPDATE source_tokens SET verse=13 WHERE id = ANY(%s)", (move_ids,))
                    _reindex_verse_tokens(cur, "SRGNT", co2_num, 13, 12)
                    _reindex_verse_tokens(cur, "SRGNT", co2_num, 13, 13)
                    co2_applied = True
            _upsert_alignment(
                cur,
                "NT",
                "SRGNT",
                "nt_verse_renumber",
                co2_num,
                "2CO 13:12-13",
                "2CO 13:12-14",
                co2_applied,
                "Split 13:12b into 13:13 and shifted benediction to 13:14 to match English Bibles.",
            )
            if co2_applied:
                nt_aligned += 1

            # 3) 3 John 1:15 -> merge onto 1:14; 4) Rev 12:18 -> merge onto 12:17
            for (b_code, ch, v_keep, v_extra, note) in [
                ("3JN", 1, 14, 15, "Merged 3 John 15 greeting onto end of v. 14 to match English 14-verse numbering."),
                ("REV", 12, 17, 18, "Merged Rev 12:18 ('And he stood on the sand of the sea') onto end of 12:17 to match English Bibles."),
            ]:
                b_num = BY_CODE[b_code].number
                cur.execute(
                    "SELECT verse, raw_text FROM source_verses WHERE edition_code='SRGNT' AND book_number=%s AND chapter=%s AND verse IN (%s, %s)",
                    (b_num, ch, v_keep, v_extra),
                )
                pair_rows = {x["verse"]: x["raw_text"] for x in cur.fetchall()}
                merged_ok = False
                if v_keep in pair_rows and v_extra in pair_rows:
                    cur.execute(
                        "UPDATE source_verses SET raw_text = raw_text || ' ' || %s WHERE edition_code='SRGNT' AND book_number=%s AND chapter=%s AND verse=%s",
                        (pair_rows[v_extra], b_num, ch, v_keep),
                    )
                    cur.execute(
                        "DELETE FROM source_verses WHERE edition_code='SRGNT' AND book_number=%s AND chapter=%s AND verse=%s",
                        (b_num, ch, v_extra),
                    )
                    cur.execute(
                        "UPDATE source_tokens SET token_index = token_index + 500, verse = %s WHERE edition_code='SRGNT' AND book_number=%s AND chapter=%s AND verse=%s",
                        (v_keep, b_num, ch, v_extra),
                    )
                    _reindex_verse_tokens(cur, "SRGNT", b_num, ch, v_keep)
                    merged_ok = True
                elif v_keep in pair_rows and v_extra not in pair_rows:
                    merged_ok = True

                _upsert_alignment(
                    cur,
                    "NT",
                    "SRGNT",
                    "nt_verse_renumber",
                    b_num,
                    f"{b_code} {ch}:{v_extra}",
                    f"{b_code} {ch}:{v_keep}",
                    merged_ok,
                    note,
                )
                if merged_ok:
                    nt_aligned += 1

            # --- B. 9 NT Adjacent Clause-Boundary Splits (Gal 2:19-20, Rom 7:9-10, Phil 2:7-8, etc.) ---
            for (b_code, ch, v_from, v_to, direction, phrase) in NT_CLAUSE_SPLITS:
                b_num = BY_CODE[b_code].number
                word_cnt = len(phrase.split())
                cur.execute(
                    "SELECT verse, raw_text FROM source_verses WHERE edition_code='SRGNT' AND book_number=%s AND chapter=%s AND verse IN (%s, %s)",
                    (b_num, ch, v_from, v_to),
                )
                pair_rows = {x["verse"]: x["raw_text"] for x in cur.fetchall()}
                from_txt = pair_rows.get(v_from)
                to_txt = pair_rows.get(v_to)
                anchor = "tail" if direction == "tail_to_next" else "head"
                updated_from = _strip_anchored_phrase(from_txt, phrase, anchor) if (from_txt and to_txt) else None

                already_on_target = bool(
                    to_txt
                    and (
                        (direction == "tail_to_next" and to_txt.strip().startswith(phrase))
                        or (direction == "head_to_prev" and to_txt.strip().endswith(phrase))
                    )
                )
                split_applied = already_on_target

                if updated_from and not already_on_target:
                    cur.execute(
                        "UPDATE source_verses SET raw_text=%s WHERE edition_code='SRGNT' AND book_number=%s AND chapter=%s AND verse=%s",
                        (updated_from, b_num, ch, v_from),
                    )
                    if direction == "tail_to_next":
                        cur.execute(
                            "UPDATE source_verses SET raw_text = %s || ' ' || raw_text WHERE edition_code='SRGNT' AND book_number=%s AND chapter=%s AND verse=%s",
                            (phrase, b_num, ch, v_to),
                        )
                        cur.execute(
                            """
                            SELECT id FROM source_tokens
                            WHERE edition_code='SRGNT' AND book_number=%s AND chapter=%s AND verse=%s
                            ORDER BY token_index DESC LIMIT %s
                            """,
                            (b_num, ch, v_from, word_cnt),
                        )
                        move_ids = [x["id"] for x in cur.fetchall()]
                        cur.execute(
                            "UPDATE source_tokens SET token_index = token_index + 200 WHERE edition_code='SRGNT' AND book_number=%s AND chapter=%s AND verse=%s",
                            (b_num, ch, v_to),
                        )
                        for offset, tid in enumerate(reversed(move_ids), start=1):
                            cur.execute("UPDATE source_tokens SET verse=%s, token_index=%s WHERE id=%s", (v_to, offset, tid))
                    else:  # head_to_prev
                        cur.execute(
                            "UPDATE source_verses SET raw_text = raw_text || ' ' || %s WHERE edition_code='SRGNT' AND book_number=%s AND chapter=%s AND verse=%s",
                            (phrase, b_num, ch, v_to),
                        )
                        cur.execute(
                            """
                            SELECT id FROM source_tokens
                            WHERE edition_code='SRGNT' AND book_number=%s AND chapter=%s AND verse=%s
                            ORDER BY token_index ASC LIMIT %s
                            """,
                            (b_num, ch, v_from, word_cnt),
                        )
                        move_ids = [x["id"] for x in cur.fetchall()]
                        for offset, tid in enumerate(move_ids, start=500):
                            cur.execute("UPDATE source_tokens SET verse=%s, token_index=%s WHERE id=%s", (v_to, offset, tid))

                    _reindex_verse_tokens(cur, "SRGNT", b_num, ch, v_from)
                    _reindex_verse_tokens(cur, "SRGNT", b_num, ch, v_to)
                    split_applied = True

                _upsert_alignment(
                    cur,
                    "NT",
                    "SRGNT",
                    "nt_clause_split",
                    b_num,
                    f"{b_code} {ch}:{v_from}",
                    f"{b_code} {ch}:{v_to}",
                    split_applied,
                    f"Moved '{phrase}' ({direction}) to align with standard English verse break.",
                )
                if split_applied:
                    nt_aligned += 1

            # --- C. Catalog All Critical-Text Omitted Verses (e.g. Matt 17:21, Acts 8:37, Rom 16:24) ---
            cur.execute(
                """
                SELECT k.book_number, k.chapter, k.verse, (b.raw_text IS NOT NULL) AS in_byz
                FROM reference_verses k
                LEFT JOIN source_verses s ON s.edition_code='SRGNT' AND s.book_number=k.book_number AND s.chapter=k.chapter AND s.verse=k.verse
                LEFT JOIN source_verses b ON b.edition_code='BYZ_RP' AND b.book_number=k.book_number AND b.chapter=k.chapter AND b.verse=k.verse
                WHERE k.version_code='KJV' AND k.book_number >= 40 AND s.raw_text IS NULL
                ORDER BY k.book_number, k.chapter, k.verse
                """
            )
            for om in cur.fetchall():
                b_code = BY_NUMBER[om["book_number"]].code
                ref = f"{b_code} {om['chapter']}:{om['verse']}"
                byz_note = "Present in BYZ_RP (AIBP); omitted in critical Greek (SRGNT) & ESV." if om["in_byz"] else "Textus Receptus / Vulgate addition omitted in both SRGNT and BYZ_RP."
                cur.execute(
                    """
                    INSERT INTO versification_alignments (testament, edition_code, alignment_type, book_number, source_ref, english_ref, applied_to_source, notes)
                    VALUES ('NT', 'SRGNT', 'nt_critical_omission', %s, %s, %s, FALSE, %s)
                    ON CONFLICT DO NOTHING
                    """,
                    (om["book_number"], ref, ref, byz_note),
                )
                nt_omissions += 1

            # --- D. Catalog All OT Hebrew WLC -> English Versification Shifts from MorphHB VerseMap.xml ---
            zip_path = RAW_DIR / "morphhb.zip"
            if zip_path.exists():
                with zipfile.ZipFile(zip_path, "r") as zf:
                    vm_name = [n for n in zf.namelist() if n.endswith("VerseMap.xml")][0]
                    root = ET.fromstring(zf.read(vm_name))
                    ns = {"vm": "http://www.APTBibleTools.com/namespace"}
                    for v_el in root.findall(".//vm:verse", ns):
                        wlc_id = v_el.attrib.get("wlc", "")
                        kjv_id = v_el.attrib.get("kjv", "")
                        v_type = v_el.attrib.get("type", "full")
                        parts = wlc_id.split(".")
                        if len(parts) != 3:
                            continue
                        b_meta = resolve_book(parts[0])
                        cur.execute(
                            """
                            INSERT INTO versification_alignments (testament, edition_code, alignment_type, book_number, source_ref, english_ref, applied_to_source, notes)
                            VALUES ('OT', 'WLC', 'ot_wlc_shift', %s, %s, %s, TRUE, %s)
                            ON CONFLICT (edition_code, alignment_type, source_ref, english_ref) DO UPDATE SET
                                applied_to_source = TRUE,
                                notes = EXCLUDED.notes
                            """,
                            (
                                b_meta.number,
                                wlc_id,
                                kjv_id,
                                f"Masoretic WLC to English versification mapping ({v_type}).",
                            ),
                        )
                        ot_mapped += 1

        conn.commit()

    return {
        "nt_boundary_alignments_applied": nt_aligned,
        "nt_critical_omissions_cataloged": nt_omissions,
        "ot_wlc_shifts_cataloged": ot_mapped,
    }
