"""Fast PostgreSQL COPY ingestion for Greek, Hebrew, and Reference Bibles."""

from __future__ import annotations
import csv
import re
import xml.etree.ElementTree as ET
import zipfile
from collections import defaultdict
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Tuple

from rich.console import Console

from .canon import BOOKS, BY_CODE, BY_NUMBER, resolve_book
from .db import PROJECT_ROOT, get_conn

console = Console()
RAW_DIR = PROJECT_ROOT / "data" / "raw"

DOWNLOAD_MANIFEST = {
    "SR.tsv": "https://raw.githubusercontent.com/Center-for-New-Testament-Restoration/SR/main/SR.tsv",
    "macula-greek.tsv": "https://raw.githubusercontent.com/Clear-Bible/macula-greek/main/Nestle1904/tsv/macula-greek-Nestle1904.tsv",
    "Byz.csv": "https://raw.githubusercontent.com/scrollmapper/bible_databases/master/formats/csv/Byz.csv",
    "WLC.csv": "https://raw.githubusercontent.com/scrollmapper/bible_databases/master/formats/csv/WLC.csv",
    "morphhb.zip": "https://codeload.github.com/openscriptures/morphhb/zip/refs/heads/master",
    "BSB.csv": "https://raw.githubusercontent.com/scrollmapper/bible_databases/master/formats/csv/BSB.csv",
    "KJV.csv": "https://raw.githubusercontent.com/scrollmapper/bible_databases/master/formats/csv/KJV.csv",
    "YLT.csv": "https://raw.githubusercontent.com/scrollmapper/bible_databases/master/formats/csv/YLT.csv",
    "engwebp_vpl.zip": "https://ebible.org/Scriptures/engwebp_vpl.zip",
}


def ensure_raw_downloads() -> None:
    """Download any missing raw manuscript or public-domain Bible files."""
    import urllib.request

    RAW_DIR.mkdir(parents=True, exist_ok=True)
    for filename, url in DOWNLOAD_MANIFEST.items():
        dest = RAW_DIR / filename
        if dest.exists() and dest.stat().st_size > 1024:
            continue
        console.print(f"[cyan]Downloading[/cyan] {filename} from {url}...")
        urllib.request.urlretrieve(url, dest)


def _clean_sr_surface(text: str) -> Tuple[str, bool]:
    """Strip apparatus symbols from SRGNT surface token while detecting paragraph markers."""
    para = "¶" in text
    # Strip textual apparatus sigla while keeping Greek letters & punctuation
    cleaned = re.sub(r"[¶˚˙˜ˆˇ▫◦\[\]<>⸂⸃⸀⸁⸄⸅]", "", text).strip()
    return (cleaned or text.strip(), para)


def _parse_macula_greek() -> Tuple[
    List[Tuple[str, int, int, int, str, bool]],
    List[Tuple],
    Dict[Tuple[int, int, int, str], List[Tuple[str, str, str, str]]],
]:
    """Parse Clear Bible Macula Greek TSV for verses, tokens, and lemma lookup map."""
    path = RAW_DIR / "macula-greek.tsv"
    verse_words: Dict[Tuple[int, int, int], List[str]] = defaultdict(list)
    tokens: List[Tuple] = []
    # Map (book, ch, v, lemma) -> list of (gloss, role, ln, referent) to enrich SRGNT
    lemma_enrichment: Dict[Tuple[int, int, int, str], List[Tuple[str, str, str, str]]] = defaultdict(list)

    ref_re = re.compile(r"^([1-3]?[A-Z]{2,3})\s+(\d+):(\d+)!(\d+)$")

    with path.open("r", encoding="utf-8") as f:
        reader = csv.DictReader(f, delimiter="\t")
        for row in reader:
            m = ref_re.match(row["ref"].strip())
            if not m:
                continue
            b_code, ch_s, v_s, idx_s = m.groups()
            book = BY_CODE[b_code].number
            ch, v, idx = int(ch_s), int(v_s), int(idx_s)
            surface = row["text"].strip()
            after = row.get("after", " ")
            verse_words[(book, ch, v)].append(surface + (after if after != "" else ""))

            gloss = (row.get("gloss") or row.get("english") or "").strip() or None
            role = (row.get("role") or "").strip() or None
            pos = (row.get("class") or "").strip() or None
            morph = (row.get("morph") or "").strip() or None
            lemma = (row.get("lemma") or "").strip() or None
            norm = (row.get("normalized") or "").strip() or None
            strongs = f"G{row['strong'].strip()}" if row.get("strong", "").strip() else None
            ln = (row.get("ln") or row.get("domain") or "").strip() or None
            ref_id = (row.get("referent") or row.get("subjref") or "").strip() or None

            tokens.append((
                "MACULA_GREEK", book, ch, v, idx,
                surface, norm, lemma, strongs, morph, pos,
                gloss, role, ln, ref_id,
            ))
            if lemma:
                lemma_enrichment[(book, ch, v, lemma)].append(
                    (gloss or "", role or "", ln or "", ref_id or "")
                )

    verses = [
        ("MACULA_GREEK", book, ch, v, "".join(words).strip(), False)
        for (book, ch, v), words in sorted(verse_words.items())
    ]
    return verses, tokens, lemma_enrichment


def _parse_srgnt(
    lemma_enrichment: Dict[Tuple[int, int, int, str], List[Tuple[str, str, str, str]]]
) -> Tuple[List[Tuple[str, int, int, int, str, bool]], List[Tuple]]:
    """Parse CNTR Statistical Restoration Greek NT (SR.tsv) and enrich with Macula glosses."""
    path = RAW_DIR / "SR.tsv"
    verse_words: Dict[Tuple[int, int, int], List[str]] = defaultdict(list)
    verse_para: Dict[Tuple[int, int, int], bool] = defaultdict(bool)
    verse_token_idx: Dict[Tuple[int, int, int], int] = defaultdict(int)
    lemma_cursor: Dict[Tuple[int, int, int, str], int] = defaultdict(int)
    tokens: List[Tuple] = []

    with path.open("r", encoding="utf-8") as f:
        reader = csv.DictReader(f, delimiter="\t")
        for row in reader:
            v_id = row["Verse"].strip()
            if len(v_id) != 8 or not v_id.isdigit():
                continue
            book = int(v_id[:2])
            ch = int(v_id[2:5])
            v = int(v_id[5:8])

            surface, is_para = _clean_sr_surface(row["Modern"])
            if is_para and verse_token_idx[(book, ch, v)] == 0:
                verse_para[(book, ch, v)] = True

            verse_token_idx[(book, ch, v)] += 1
            idx = verse_token_idx[(book, ch, v)]
            verse_words[(book, ch, v)].append(surface)

            koine = (row.get("Koine") or "").strip() or None
            lemma = (row.get("Lemma") or "").strip() or None
            esn = (row.get("ESN") or "").strip()
            strongs = f"G{int(esn) // 10}" if esn.isdigit() else (esn or None)
            pos = (row.get("Role") or "").strip() or None
            morph = (row.get("Morphology") or "").strip() or None

            gloss, syn_role, ln, ref_id = None, None, None, None
            if lemma and (book, ch, v, lemma) in lemma_enrichment:
                matches = lemma_enrichment[(book, ch, v, lemma)]
                cur = lemma_cursor[(book, ch, v, lemma)]
                picked = matches[min(cur, len(matches) - 1)]
                lemma_cursor[(book, ch, v, lemma)] += 1
                gloss = picked[0] or None
                syn_role = picked[1] or None
                ln = picked[2] or None
                ref_id = picked[3] or None

            tokens.append((
                "SRGNT", book, ch, v, idx,
                surface, koine, lemma, strongs, morph, pos,
                gloss, syn_role, ln, ref_id,
            ))

    verses = [
        ("SRGNT", book, ch, v, " ".join(words).strip(), verse_para[(book, ch, v)])
        for (book, ch, v), words in sorted(verse_words.items())
    ]
    return verses, tokens


def _extract_w_dict(w_el: ET.Element, is_ketiv: bool = False) -> Optional[Dict[str, Any]]:
    raw_w = (w_el.text or "").strip()
    if not raw_w:
        return None
    clean_w = raw_w.replace("/", "")
    lemma_attr = (w_el.attrib.get("lemma") or "").strip()
    morph_attr = (w_el.attrib.get("morph") or "").strip() or None
    num_m = re.search(r"(\d+)", lemma_attr)
    strongs = f"H{num_m.group(1)}" if num_m else None
    pos = morph_attr[:3] if morph_attr else None
    return {
        "surface": clean_w,
        "normalized": raw_w,
        "lemma": lemma_attr or None,
        "strongs": strongs,
        "morph": morph_attr,
        "pos": pos,
        "syntax_role": "ketiv" if is_ketiv else None,
        "maqqef_after": False,
        "is_ketiv": is_ketiv,
    }


def _join_wlc_words(items: List[Dict[str, Any]]) -> str:
    parts: List[str] = []
    for idx, it in enumerate(items):
        suffix = "־" if (it.get("maqqef_after") and idx < len(items) - 1) else (" " if idx < len(items) - 1 else "")
        parts.append(it["surface"] + suffix)
    return "".join(parts).strip() + "׃"


def _parse_morphhb() -> Tuple[List[Tuple[str, int, int, int, str, bool]], List[Tuple]]:
    """
    Parse OpenScriptures MorphHB XML archive for full OT Hebrew/Aramaic verses and tokens:
      1. Resolves all 1,260 Masoretic Ketiv/Qere variants to vocalized Qere words while tagging
         `syntax_role='qere (ketiv=...)'` so blind prompts carry both vocalized Qere and Ketiv provenance.
      2. Marks Masoretic Petuchah (`x-pe`) and Setumah (`x-samekh`) paragraph boundaries.
      3. Applies MorphHB `VerseMap.xml` across all 39 OT books (1,971 full-verse shifts, 6 sub-verse
         partial splits/merges across 1 Kings, Isaiah 63-64, and Psalm 13, plus Psalm superscriptions)
         so chapter and verse numbers align with standard English citations.
    """
    zip_path = RAW_DIR / "morphhb.zip"
    ns = {"osis": "http://www.bibletechnologies.net/2003/OSIS/namespace"}
    ns_vm = {"vm": "http://www.APTBibleTools.com/namespace"}

    raw_verses: Dict[Tuple[int, int, int], Dict[str, Any]] = {}
    full_map: Dict[Tuple[int, int, int], Tuple[int, int, int]] = {}

    with zipfile.ZipFile(zip_path, "r") as zf:
        vm_members = [n for n in zf.namelist() if n.endswith("VerseMap.xml")]
        if vm_members:
            vm_root = ET.fromstring(zf.read(vm_members[0]))
            for el in vm_root.findall(".//vm:verse", ns_vm):
                w_ref = el.attrib.get("wlc", "")
                k_ref = el.attrib.get("kjv", "")
                tp = el.attrib.get("type", "full")
                if tp == "full" or w_ref == "1Kgs.22.44":
                    wb, wc, wv = w_ref.split(".")
                    kb, kc, kv = k_ref.split("!")[0].split(".")
                    full_map[(resolve_book(wb).number, int(wc), int(wv))] = (
                        resolve_book(kb).number,
                        int(kc),
                        int(kv),
                    )

        xml_files = sorted(
            n for n in zf.namelist()
            if "/wlc/" in n and n.endswith(".xml") and not n.endswith("VerseMap.xml")
        )
        for member in xml_files:
            root = ET.fromstring(zf.read(member))
            prev_ended_para = True
            last_ch = None
            for verse_el in root.findall(".//osis:verse", ns):
                osis_id = verse_el.attrib.get("osisID", "")
                parts = osis_id.split(".")
                if len(parts) != 3:
                    continue
                try:
                    b_meta = resolve_book(parts[0])
                    ch, v = int(parts[1]), int(parts[2])
                except (KeyError, ValueError):
                    continue

                if ch != last_ch:
                    prev_ended_para = True
                    last_ch = ch

                starts_para = prev_ended_para or (v == 1)
                ended_para = False
                items: List[Dict[str, Any]] = []
                pending_ketiv: List[int] = []

                for child in verse_el:
                    tag = child.tag.split("}")[-1]
                    if tag == "w":
                        is_k = child.attrib.get("type") == "x-ketiv"
                        wd = _extract_w_dict(child, is_ketiv=is_k)
                        if wd is None:
                            continue
                        items.append(wd)
                        if is_k:
                            pending_ketiv.append(len(items) - 1)
                    elif tag == "seg":
                        seg_t = child.attrib.get("type", "")
                        if seg_t == "x-maqqef" and items:
                            items[-1]["maqqef_after"] = True
                        elif seg_t in ("x-pe", "x-samekh"):
                            ended_para = True
                    elif tag == "note" and child.attrib.get("type") == "variant":
                        qere_items: List[Dict[str, Any]] = []
                        for rdg in child.findall(".//osis:rdg[@type='x-qere']", ns):
                            for rc in rdg:
                                rtag = rc.tag.split("}")[-1]
                                if rtag == "w":
                                    qwd = _extract_w_dict(rc, is_ketiv=False)
                                    if qwd is not None:
                                        qere_items.append(qwd)
                                elif rtag == "seg" and rc.attrib.get("type") == "x-maqqef" and qere_items:
                                    qere_items[-1]["maqqef_after"] = True

                        ketiv_surf = " ".join(items[i]["surface"] for i in pending_ketiv)
                        trail_maq = items[pending_ketiv[-1]]["maqqef_after"] if pending_ketiv else False
                        role_label = f"qere (ketiv={ketiv_surf})" if ketiv_surf else "qere"
                        for qi in qere_items:
                            qi["syntax_role"] = role_label
                        if qere_items and trail_maq:
                            qere_items[-1]["maqqef_after"] = True

                        if pending_ketiv:
                            first_k = pending_ketiv[0]
                            ketiv_set = set(pending_ketiv)
                            rebuilt: List[Dict[str, Any]] = []
                            inserted = False
                            for idx_i, old_it in enumerate(items):
                                if idx_i in ketiv_set:
                                    if idx_i == first_k and not inserted:
                                        rebuilt.extend(qere_items)
                                        inserted = True
                                else:
                                    rebuilt.append(old_it)
                            items = rebuilt
                            pending_ketiv = []
                        else:
                            items.extend(qere_items)

                prev_ended_para = ended_para
                if items:
                    raw_verses[(b_meta.number, ch, v)] = {"items": items, "para": starts_para}

    # --- Apply 5 Sub-Verse Partial Boundary Splits (1 Kings 18:34, 20:3, 22:21; Isa 63:19; Ps 13:6) ---
    # 1) 1Kgs 18:34a (first 10 words up to atnach on הָעֵצִ֑ים) -> append onto 1Kgs 18:33
    if (11, 18, 33) in raw_verses and (11, 18, 34) in raw_verses:
        v34 = raw_verses[(11, 18, 34)]["items"]
        split_i = next((i + 1 for i, t in enumerate(v34) if "\u0591" in t["surface"]), 10)
        raw_verses[(11, 18, 33)]["items"][-1]["maqqef_after"] = False
        raw_verses[(11, 18, 33)]["items"].extend(v34[:split_i])
        raw_verses[(11, 18, 34)]["items"] = v34[split_i:]

    # 2) 1Kgs 20:3a (first 2 words וַיֹּ֣אמֶר ל֗וֹ) -> append onto 1Kgs 20:2
    if (11, 20, 2) in raw_verses and (11, 20, 3) in raw_verses:
        v3 = raw_verses[(11, 20, 3)]["items"]
        raw_verses[(11, 20, 2)]["items"][-1]["maqqef_after"] = False
        raw_verses[(11, 20, 2)]["items"].extend(v3[:2])
        raw_verses[(11, 20, 3)]["items"] = v3[2:]

    # 3) 1Kgs 22:21b (after atnach on אֲפַתֶּ֑נּוּ) -> prepend onto 1Kgs 22:22
    if (11, 22, 21) in raw_verses and (11, 22, 22) in raw_verses:
        v21 = raw_verses[(11, 22, 21)]["items"]
        split_i = next((i + 1 for i, t in enumerate(v21) if "\u0591" in t["surface"]), 8)
        tail = v21[split_i:]
        if tail:
            tail[-1]["maqqef_after"] = False
            raw_verses[(11, 22, 21)]["items"] = v21[:split_i]
            raw_verses[(11, 22, 22)]["items"] = tail + raw_verses[(11, 22, 22)]["items"]

    # --- Map All 39 OT Books to Standard English Chapter & Verse Coordinates ---
    aligned: Dict[Tuple[int, int, int], Dict[str, Any]] = {}

    def _append_into(target_key: Tuple[int, int, int], new_items: List[Dict[str, Any]], para: bool) -> None:
        if not new_items:
            return
        copied = [dict(x) for x in new_items]
        copied[-1]["maqqef_after"] = False
        if target_key not in aligned:
            aligned[target_key] = {"items": copied, "para": para}
        else:
            aligned[target_key]["items"][-1]["maqqef_after"] = False
            aligned[target_key]["items"].extend(copied)

    for key in sorted(raw_verses):
        entry = raw_verses[key]
        its = entry["items"]
        para = entry["para"]

        # 4) Isa 63:19 -> 63:19a stays 63:19; 63:19b (after atnach on עֲלֵיהֶ֑ם) becomes English Isa 64:1
        if key == (23, 63, 19):
            split_i = next((i + 1 for i, t in enumerate(its) if "\u0591" in t["surface"]), 9)
            _append_into((23, 63, 19), its[:split_i], para)
            _append_into((23, 64, 1), its[split_i:], True)
            continue

        # 5) Ps 13:6 -> first 6 words (up to בִּֽישׁוּעָ֫תֶ֥ךָ) map to English Ps 13:5; rest stays Ps 13:6
        if key == (19, 13, 6):
            _append_into((19, 13, 5), its[:6], para)
            _append_into((19, 13, 6), its[6:], False)
            continue

        target = full_map.get(key, key)
        _append_into(target, its, para)

    verse_rows: List[Tuple[str, int, int, int, str, bool]] = []
    tokens: List[Tuple] = []
    for (book, ch, v) in sorted(aligned):
        v_obj = aligned[(book, ch, v)]
        v_items = v_obj["items"]
        text = _join_wlc_words(v_items)
        verse_rows.append(("WLC", book, ch, v, text, bool(v_obj["para"])))
        for tok_idx, it in enumerate(v_items, start=1):
            tokens.append((
                "WLC", book, ch, v, tok_idx,
                it["surface"], it["normalized"], it["lemma"], it["strongs"],
                it["morph"], it["pos"], None, it["syntax_role"], None, None,
            ))

    return verse_rows, tokens


def refresh_wlc_corpus() -> Dict[str, int]:
    """Re-ingest only the WLC Hebrew/Aramaic OT source verses & tokens (Qere + English versification)."""
    wlc_verses, wlc_tokens = _parse_morphhb()
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("DELETE FROM source_tokens WHERE edition_code = 'WLC'")
            cur.execute("DELETE FROM source_verses WHERE edition_code = 'WLC'")
            with cur.copy(
                "COPY source_verses (edition_code, book_number, chapter, verse, raw_text, paragraph_break) FROM STDIN"
            ) as copy:
                for row in wlc_verses:
                    copy.write_row(row)
            with cur.copy(
                """
                COPY source_tokens (
                    edition_code, book_number, chapter, verse, token_index,
                    surface, normalized, lemma, strongs, morph, pos,
                    gloss, syntax_role, semantic_domain, referent
                ) FROM STDIN
                """
            ) as copy:
                for row in wlc_tokens:
                    copy.write_row(row)
            cur.execute(
                "UPDATE versification_alignments SET applied_to_source = TRUE WHERE edition_code = 'WLC'"
            )
        conn.commit()
    return {"wlc_verses": len(wlc_verses), "wlc_tokens": len(wlc_tokens)}


def _parse_scrollmapper_csv(
    csv_path: Path, code: str, testament_filter: Optional[str] = None
) -> List[Tuple[str, int, int, int, str]]:
    """Parse Scrollmapper Book,Chapter,Verse,Text CSV."""
    rows_map: Dict[Tuple[int, int, int], str] = {}
    with csv_path.open("r", encoding="utf-8-sig") as f:
        reader = csv.DictReader(f)
        for r in reader:
            text = (r.get("Text") or "").strip()
            if not text:
                continue
            b_meta = resolve_book(r["Book"])
            if testament_filter and b_meta.testament != testament_filter:
                continue
            ch, v = int(r["Chapter"]), int(r["Verse"])
            rows_map[(b_meta.number, ch, v)] = text

    return [
        (code, book, ch, v, txt)
        for (book, ch, v), txt in sorted(rows_map.items())
    ]


def _parse_web_zip(zip_path: Path) -> List[Tuple[str, int, int, int, str]]:
    """Parse World English Bible eBible VPL zip archive (canonical 66 books)."""
    line_re = re.compile(r"^([1-3A-Z]{3})\s+(\d+):(\d+)\s+(.+)$")
    rows_map: Dict[Tuple[int, int, int], str] = {}
    with zipfile.ZipFile(zip_path, "r") as zf:
        raw_txt = zf.read("engwebp_vpl.txt").decode("utf-8-sig")
        for line in raw_txt.splitlines():
            m = line_re.match(line.strip())
            if not m:
                continue
            b_code, ch_s, v_s, text = m.groups()
            try:
                book = resolve_book(b_code).number
            except KeyError:
                # Skip Deuterocanon/Apocrypha codes outside 66-book canon
                continue
            rows_map[(book, int(ch_s), int(v_s))] = text.strip()
    return [
        ("WEB", book, ch, v, txt)
        for (book, ch, v), txt in sorted(rows_map.items())
    ]


SQL_DIR = PROJECT_ROOT / "sql"

DEFAULT_BENCHMARK_PASSAGES = [
    ("jhn-1-1-5", "John 1:1–5", "Prologue · Logos, Creation & Light (Greek NT)", 43, 1, 1, 5, 1),
    ("jhn-3-16-21", "John 3:16–21", "Nicodemus · Ultimate Memorization-Resistance Test (Greek NT)", 43, 3, 16, 21, 2),
    ("php-2-5-11", "Philippians 2:5–11", "The Christ Hymn · Kenosis & Exaltation (Greek NT)", 50, 2, 5, 11, 3),
    ("rom-8-28-32", "Romans 8:28–32", "Golden Chain · Pauline Logic & Forensic Terms (Greek NT)", 45, 8, 28, 32, 4),
    ("psa-23-1-6", "Psalm 23:1–6", "The Shepherd Psalm · Hebrew Poetry & Chesed (Hebrew OT)", 19, 23, 1, 6, 5),
]


def apply_schema_migrations(conn=None) -> List[str]:
    """Apply idempotent SQL schema migrations in sorted order."""
    sql_files = sorted(SQL_DIR.glob("*.sql"))
    applied: List[str] = []
    if conn is not None:
        with conn.cursor() as cur:
            for path in sql_files:
                cur.execute(path.read_text(encoding="utf-8"))
                applied.append(path.name)
        conn.commit()
    else:
        with get_conn() as own_conn:
            with own_conn.cursor() as cur:
                for path in sql_files:
                    cur.execute(path.read_text(encoding="utf-8"))
                    applied.append(path.name)
            own_conn.commit()
    return applied


def run_full_ingestion() -> Dict[str, int]:
    """Populate books, source_editions, source_verses, source_tokens, and reference Bibles."""
    apply_schema_migrations()
    ensure_raw_downloads()

    console.print("[bold]1/4 Parsing reference English Bibles (KJV, BSB, WEB, YLT)...[/bold]")
    kjv_rows = _parse_scrollmapper_csv(RAW_DIR / "KJV.csv", "KJV")
    bsb_rows = _parse_scrollmapper_csv(RAW_DIR / "BSB.csv", "BSB")
    ylt_rows = _parse_scrollmapper_csv(RAW_DIR / "YLT.csv", "YLT")
    web_rows = _parse_web_zip(RAW_DIR / "engwebp_vpl.zip")

    # Compute chapter_count & verse_count per book from KJV canonical grid
    book_chapters: Dict[int, set] = defaultdict(set)
    book_verses: Dict[int, int] = defaultdict(int)
    for _, b_num, ch, _, _ in kjv_rows:
        book_chapters[b_num].add(ch)
        book_verses[b_num] += 1

    console.print("[bold]2/4 Parsing Greek New Testament editions (Macula Nestle1904, SRGNT, Byzantine RP)...[/bold]")
    mac_verses, mac_tokens, lemma_enrichment = _parse_macula_greek()
    sr_verses, sr_tokens = _parse_srgnt(lemma_enrichment)
    byz_raw = _parse_scrollmapper_csv(RAW_DIR / "Byz.csv", "BYZ_RP", testament_filter="NT")
    byz_verses = [(code, b, c, v, t, False) for (code, b, c, v, t) in byz_raw]

    console.print("[bold]3/4 Parsing Hebrew & Aramaic Old Testament (WLC + OpenScriptures MorphHB)...[/bold]")
    wlc_verses, wlc_tokens = _parse_morphhb()

    console.print("[bold]4/4 Bulk-loading into PostgreSQL (`openbible_local`) via COPY...[/bold]")
    with get_conn() as conn:
        with conn.cursor() as cur:
            # Upsert 66 canonical books
            for b in BOOKS:
                cur.execute(
                    """
                    INSERT INTO books (book_number, code, osis_code, name, testament, chapter_count, verse_count)
                    VALUES (%s, %s, %s, %s, %s, %s, %s)
                    ON CONFLICT (book_number) DO UPDATE SET
                        code = EXCLUDED.code,
                        osis_code = EXCLUDED.osis_code,
                        name = EXCLUDED.name,
                        chapter_count = EXCLUDED.chapter_count,
                        verse_count = EXCLUDED.verse_count
                    """,
                    (
                        b.number, b.code, b.osis, b.name, b.testament,
                        len(book_chapters[b.number]), book_verses[b.number],
                    ),
                )

            for bp in DEFAULT_BENCHMARK_PASSAGES:
                cur.execute(
                    """
                    INSERT INTO benchmark_passages (slug, label, subtitle, book_number, chapter, verse_start, verse_end, sort_order)
                    VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
                    ON CONFLICT (slug) DO UPDATE SET
                        label = EXCLUDED.label,
                        subtitle = EXCLUDED.subtitle,
                        book_number = EXCLUDED.book_number,
                        chapter = EXCLUDED.chapter,
                        verse_start = EXCLUDED.verse_start,
                        verse_end = EXCLUDED.verse_end,
                        sort_order = EXCLUDED.sort_order
                    """,
                    bp,
                )

            editions = [
                (
                    "SRGNT",
                    "Statistical Restoration Greek New Testament",
                    "grc",
                    "NT",
                    "CC BY 4.0",
                    "https://github.com/Center-for-New-Testament-Restoration/SR",
                    "Alan Bunning, Center for New Testament Restoration (CNTR), enriched with Clear Bible Macula glosses.",
                ),
                (
                    "MACULA_GREEK",
                    "Nestle 1904 Greek NT + Clear Bible Macula Treebank",
                    "grc",
                    "NT",
                    "Public Domain (Nestle 1904) / CC BY 4.0 (Macula)",
                    "https://github.com/Clear-Bible/macula-greek",
                    "Eberhard Nestle 1904 GNT with Clear Bible Inc. syntactic, semantic, and referent annotations.",
                ),
                (
                    "BYZ_RP",
                    "Robinson-Pierpont Byzantine Majority Greek NT",
                    "grc",
                    "NT",
                    "Public Domain",
                    "https://github.com/byztxt/byzantine-majority-text",
                    "Maurice A. Robinson & William G. Pierpont, The New Testament in the Original Greek: Byzantine Textform.",
                ),
                (
                    "WLC",
                    "Westminster Leningrad Codex + OpenScriptures MorphHB",
                    "heb",
                    "OT",
                    "Public Domain (WLC) / CC BY 4.0 (MorphHB)",
                    "https://github.com/openscriptures/morphhb",
                    "J. Alan Groves Center Westminster Leningrad Codex with Open Scriptures Hebrew Bible morphology.",
                ),
            ]
            for ed in editions:
                cur.execute(
                    """
                    INSERT INTO source_editions (code, name, language, testament, license, source_url, citation)
                    VALUES (%s, %s, %s, %s, %s, %s, %s)
                    ON CONFLICT (code) DO UPDATE SET
                        name = EXCLUDED.name,
                        license = EXCLUDED.license,
                        source_url = EXCLUDED.source_url,
                        citation = EXCLUDED.citation,
                        loaded_at = NOW()
                    """,
                    ed,
                )

            # Clear & bulk COPY source_verses and source_tokens for public editions
            cur.execute(
                "UPDATE versification_alignments SET applied_to_source = FALSE WHERE edition_code = 'SRGNT' AND applied_to_source = TRUE"
            )
            cur.execute("DELETE FROM source_tokens WHERE edition_code IN ('SRGNT', 'MACULA_GREEK', 'WLC')")
            cur.execute("DELETE FROM source_verses WHERE edition_code IN ('SRGNT', 'MACULA_GREEK', 'BYZ_RP', 'WLC')")

            all_source_verses = sr_verses + mac_verses + byz_verses + wlc_verses
            with cur.copy(
                "COPY source_verses (edition_code, book_number, chapter, verse, raw_text, paragraph_break) FROM STDIN"
            ) as copy:
                for row in all_source_verses:
                    copy.write_row(row)

            all_source_tokens = sr_tokens + mac_tokens + wlc_tokens
            with cur.copy(
                """
                COPY source_tokens (
                    edition_code, book_number, chapter, verse, token_index,
                    surface, normalized, lemma, strongs, morph, pos,
                    gloss, syntax_role, semantic_domain, referent
                ) FROM STDIN
                """
            ) as copy:
                for row in all_source_tokens:
                    copy.write_row(row)

            ref_versions = [
                ("BSB", "Berean Standard Bible", "en", "CC0 Public Domain", False, "https://berean.bible"),
                ("WEB", "World English Bible", "en", "Public Domain", False, "https://worldenglish.bible"),
                ("KJV", "King James Version (1769)", "en", "Public Domain", False, "https://github.com/scrollmapper/bible_databases"),
                ("YLT", "Young's Literal Translation (1898)", "en", "Public Domain", False, "https://github.com/scrollmapper/bible_databases"),
            ]
            for rv in ref_versions:
                cur.execute(
                    """
                    INSERT INTO reference_versions (code, name, language, license, is_private, source_url)
                    VALUES (%s, %s, %s, %s, %s, %s)
                    ON CONFLICT (code) DO UPDATE SET
                        name = EXCLUDED.name,
                        license = EXCLUDED.license,
                        loaded_at = NOW()
                    """,
                    rv,
                )

            cur.execute("DELETE FROM reference_verses WHERE version_code IN ('BSB', 'WEB', 'KJV', 'YLT')")
            all_ref_verses = bsb_rows + web_rows + kjv_rows + ylt_rows
            with cur.copy(
                "COPY reference_verses (version_code, book_number, chapter, verse, text) FROM STDIN"
            ) as copy:
                for row in all_ref_verses:
                    copy.write_row(row)

        conn.commit()

    from .versification import apply_and_catalog_versification

    vers_summary = apply_and_catalog_versification()
    summary = {
        "books": len(BOOKS),
        "source_verses": len(all_source_verses),
        "source_tokens": len(all_source_tokens),
        "reference_verses": len(all_ref_verses),
        **vers_summary,
    }
    console.print(f"[green bold]Ingestion complete:[/green bold] {summary}")
    return summary


def import_private_reference(
    code: str,
    name: str,
    file_path: Path,
    language: str = "en",
) -> int:
    """Import a local comparison Bible file (CSV or TSV) flagged as private."""
    code = code.strip().upper()
    rows_map: Dict[Tuple[int, int, int], str] = {}
    ref_line_re = re.compile(r"^(.+?)\s+(\d+):(\d+)\t(.+)$")

    raw_text = file_path.read_text(encoding="utf-8-sig")
    first_line = raw_text.splitlines()[0] if raw_text else ""

    if "," in first_line and "Book" in first_line and "Chapter" in first_line:
        for _, b, c, v, txt in _parse_scrollmapper_csv(file_path, code):
            rows_map[(b, c, v)] = txt
    else:
        for line in raw_text.splitlines():
            line = line.strip()
            if not line or line.startswith("#") or line.startswith("Verse\t"):
                continue
            m = ref_line_re.match(line)
            if m:
                b_name, ch_s, v_s, txt = m.groups()
                b_meta = resolve_book(b_name)
                rows_map[(b_meta.number, int(ch_s), int(v_s))] = txt.strip()
                continue
            parts = line.split("\t")
            if len(parts) >= 4:
                if parts[0].strip().lower() in ("book", "verse") and not parts[1].strip().isdigit():
                    continue
                b_meta = resolve_book(parts[0])
                rows_map[(b_meta.number, int(parts[1]), int(parts[2]))] = parts[3].strip()

    if not rows_map:
        raise ValueError(f"Could not parse any Bible verses from {file_path}")

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                INSERT INTO reference_versions (code, name, language, license, is_private, source_url)
                VALUES (%s, %s, %s, 'Private Local Comparison Only (Not Distributed)', TRUE, %s)
                ON CONFLICT (code) DO UPDATE SET
                    name = EXCLUDED.name,
                    language = EXCLUDED.language,
                    is_private = TRUE,
                    loaded_at = NOW()
                """,
                (code, name, language, str(file_path)),
            )
            cur.execute("DELETE FROM reference_verses WHERE version_code = %s", (code,))
            with cur.copy(
                "COPY reference_verses (version_code, book_number, chapter, verse, text) FROM STDIN"
            ) as copy:
                for (b, c, v), txt in sorted(rows_map.items()):
                    copy.write_row((code, b, c, v, txt))
        conn.commit()
    return len(rows_map)
