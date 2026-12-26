"""Gemini 4 Interactions & Decisions API blind root-text translation pipeline with token/cost ledger."""

from __future__ import annotations
import hashlib
import json
import os
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from decimal import Decimal
from typing import Any, Dict, List, Optional, Tuple

from pydantic import BaseModel, Field

from .canon import BookMeta, resolve_book
from .db import get_conn


ACTIVE_DEFAULT_FLAVOR = "clear-modern"

# Gospel pericopes omitted or truncated in ultra-minimalist SRGNT where modern Bibles
# (ESV, NIV, NABRE, BSB) include the verses and Public Domain MACULA_GREEK (Nestle 1904)
# provides clean polytonic Greek + morphological tokens.
# Tuple: (book_code, chapter, verse_start, verse_end, bracket_in_critical_traditions)
SRGNT_GOSPEL_OVERLAYS: List[Tuple[str, int, int, int, bool]] = [
    ("MAT", 16, 2, 3, False),   # Weather-signs proverb (SRGNT truncates 16:2 & omits 16:3)
    ("MRK", 16, 9, 20, True),   # Longer Ending of Mark ([[double-bracketed]] in critical editions)
    ("LUK", 22, 43, 44, False), # Angel & sweat like drops of blood in Gethsemane
    ("LUK", 23, 34, 34, False), # "Father, forgive them..." prayer on the cross (SRGNT omits 23:34a)
    ("JHN", 7, 53, 53, True),   # Pericope Adulterae start ([[double-bracketed]] in critical editions)
    ("JHN", 8, 1, 11, True),    # Pericope Adulterae continuation ([[double-bracketed]] in critical editions)
    ("REV", 13, 7, 7, False),   # War against the saints clause (SRGNT drops 13:7a via homoioteleuton)
    ("REV", 17, 12, 12, False), # SRGNT 1-letter tau/pi erratum (οὕτω G3779 vs unanimous οὔπω G3768 'not yet')
]

# Ecclesial traditions that receive Mark 16:9-20 and John 7:53-8:11 as unbracketed canonical text
UNBRACKETED_PERICOPE_FLAVORS = {"patristic-byzantine", "catholic-literary"}


def get_srgnt_overlay_ranges(book_code: str, chapter: int) -> List[Tuple[int, int, bool]]:
    return [
        (v_start, v_end, bracketed)
        for (b_code, ch, v_start, v_end, bracketed) in SRGNT_GOSPEL_OVERLAYS
        if b_code == book_code and ch == chapter
    ]


def _capitalize_leading_alpha(text: str) -> str:
    """Ensure chapter-opening verse [V1] starts with an uppercase letter after any leading quote/bracket."""
    for idx, ch in enumerate(text):
        if ch.isalpha():
            if ch.islower():
                return text[:idx] + ch.upper() + text[idx + 1 :]
            return text
        if ch not in "\"'“‘([ ":
            return text
    return text


def apply_tradition_brackets(
    book_code: str,
    chapter: int,
    flavor_slug: str,
    translated_map: Dict[int, str],
) -> Dict[int, str]:
    """
    Wrap major non-original pericopes (Mark 16:9-20, John 7:53, John 8:1-11) in [[double brackets]]
    for critical-text/ESV-aligned traditions (AIBM, AIBL, AIBH, AIBG), while leaving them unbracketed
    in Byzantine (AIBP) and Catholic (AIBC) traditions.
    """
    overlays = get_srgnt_overlay_ranges(book_code, chapter)
    if not overlays:
        return translated_map

    out = dict(translated_map)
    for (v_start, v_end, should_bracket) in overlays:
        if not should_bracket:
            continue
        present = [v for v in sorted(out) if v_start <= v <= v_end]
        if not present:
            continue
        # Strip any model-emitted outer brackets first to prevent [[[[...]]]]
        for v in present:
            cleaned = out[v].strip()
            if cleaned.startswith("[["):
                cleaned = cleaned[2:].lstrip()
            if cleaned.endswith("]]"):
                cleaned = cleaned[:-2].rstrip()
            out[v] = cleaned
        if flavor_slug not in UNBRACKETED_PERICOPE_FLAVORS:
            out[present[0]] = f"[[{out[present[0]]}"
            out[present[-1]] = f"{out[present[-1]]}]]"
    return out


def fetch_effective_source_verses_for_book(
    cur,
    edition_code: str,
    book: BookMeta,
) -> Dict[Tuple[int, int], str]:
    """Return {(chapter, verse): raw_text} for an edition, overlaying MACULA_GREEK for SRGNT Gospel pericopes."""
    cur.execute(
        """
        SELECT chapter, verse, raw_text
        FROM source_verses
        WHERE edition_code = %s AND book_number = %s
        ORDER BY chapter, verse
        """,
        (edition_code, book.number),
    )
    rows = {(r["chapter"], r["verse"]): r["raw_text"] for r in cur.fetchall()}
    if edition_code == "SRGNT":
        for (b_code, ch, v_start, v_end, _) in SRGNT_GOSPEL_OVERLAYS:
            if b_code != book.code:
                continue
            cur.execute(
                """
                SELECT chapter, verse, raw_text
                FROM source_verses
                WHERE edition_code = 'MACULA_GREEK'
                  AND book_number = %s AND chapter = %s AND verse BETWEEN %s AND %s
                ORDER BY verse
                """,
                (book.number, ch, v_start, v_end),
            )
            for r in cur.fetchall():
                rows[(r["chapter"], r["verse"])] = r["raw_text"]
    return rows


SUPPORTED_THINKING_LEVELS: Dict[str, List[str]] = {
    "gemini-4-carbon": ["low", "medium", "high"],
    "gemini-4-neon": ["low", "medium", "high", "xhigh"],
    "gemini-helium": ["minimal", "low", "medium", "high", "xhigh"],
    "gemini-3.5-flash-lite": ["minimal", "low", "medium", "high"],
}

DEFAULT_THINKING_LEVEL: Dict[str, str] = {
    "gemini-4-carbon": "medium",
    "gemini-4-neon": "medium",
    "gemini-helium": "medium",
    "gemini-3.5-flash-lite": "low",
}


class VerseTranslationItem(BaseModel):
    v: int = Field(description="Anonymized verse index matching [V1], [V2], ... in the root input.")
    text: str = Field(description="Pure translated scripture verse text only—zero commentary, notes, or verse numbers.")


class ChapterTranslationOutput(BaseModel):
    verses: List[VerseTranslationItem] = Field(
        description="Complete ordered list of translated verses matching every [V#] in the input."
    )


def normalize_thinking_level(model_id: str, requested: Optional[str]) -> str:
    allowed = SUPPORTED_THINKING_LEVELS.get(model_id, ["low", "medium", "high"])
    if requested and requested in allowed:
        return requested
    return DEFAULT_THINKING_LEVEL.get(model_id, allowed[0])


def fetch_blind_chapter_packet(
    book: BookMeta,
    chapter: int,
    edition_code: str,
    verse_start: Optional[int] = None,
    verse_end: Optional[int] = None,
) -> Tuple[List[Dict[str, Any]], str]:
    """
    Build a blind root-manuscript prompt packet for (book, chapter[, verse_start..verse_end])
    with book names and chapter citations stripped.
    Uses [V#] markers plus word-by-word lemma, Strong's ID, morphology, and syntax role
    strictly from the selected manuscript edition (never cross-attaching critical SRGNT
    token parses onto Byzantine BYZ_RP variant text).
    """
    range_sql = ""
    params: List[Any] = [edition_code, book.number, chapter]
    if verse_start is not None and verse_end is not None:
        range_sql = " AND verse BETWEEN %s AND %s"
        params.extend([verse_start, verse_end])

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                f"""
                SELECT verse, raw_text, paragraph_break
                FROM source_verses
                WHERE edition_code = %s AND book_number = %s AND chapter = %s{range_sql}
                ORDER BY verse
                """,
                params,
            )
            verses = cur.fetchall()
            if not verses:
                raise ValueError(f"No root verses found for {edition_code} {book.code} {chapter}")

            cur.execute(
                f"""
                SELECT verse, token_index, surface, lemma, strongs, morph, pos, gloss, syntax_role
                FROM source_tokens
                WHERE edition_code = %s AND book_number = %s AND chapter = %s{range_sql}
                ORDER BY verse, token_index
                """,
                params,
            )
            tokens_by_verse: Dict[int, List[Dict[str, Any]]] = {}
            for tok in cur.fetchall():
                tokens_by_verse.setdefault(tok["verse"], []).append(tok)

            if edition_code == "SRGNT":
                overlays = get_srgnt_overlay_ranges(book.code, chapter)
                if overlays:
                    verses_by_num = {v["verse"]: dict(v) for v in verses}
                    for (ov_start, ov_end, _) in overlays:
                        eff_start = max(ov_start, verse_start) if verse_start is not None else ov_start
                        eff_end = min(ov_end, verse_end) if verse_end is not None else ov_end
                        if eff_start > eff_end:
                            continue
                        cur.execute(
                            """
                            SELECT verse, raw_text, paragraph_break
                            FROM source_verses
                            WHERE edition_code = 'MACULA_GREEK'
                              AND book_number = %s AND chapter = %s AND verse BETWEEN %s AND %s
                            ORDER BY verse
                            """,
                            (book.number, chapter, eff_start, eff_end),
                        )
                        for ov_row in cur.fetchall():
                            verses_by_num[ov_row["verse"]] = dict(ov_row)

                        cur.execute(
                            """
                            SELECT verse, token_index, surface, lemma, strongs, morph, pos, gloss, syntax_role
                            FROM source_tokens
                            WHERE edition_code = 'MACULA_GREEK'
                              AND book_number = %s AND chapter = %s AND verse BETWEEN %s AND %s
                            ORDER BY verse, token_index
                            """,
                            (book.number, chapter, eff_start, eff_end),
                        )
                        ov_toks: Dict[int, List[Dict[str, Any]]] = {}
                        for tok in cur.fetchall():
                            ov_toks.setdefault(tok["verse"], []).append(tok)
                        tokens_by_verse.update(ov_toks)
                    verses = [verses_by_num[k] for k in sorted(verses_by_num)]

    lines: List[str] = []
    lang_label = "Koine Greek" if book.testament == "NT" else "Biblical Hebrew / Aramaic"
    lines.append(f"SOURCE MANUSCRIPT STREAM: {lang_label} (Anonymized Passage — translate strictly from root tokens)")
    if edition_code == "BYZ_RP":
        lines.append("NOTE: Authoritative verse text follows Byzantine Majority Greek stream; translate every clause and variant directly from the Greek ROOT line.")
    lines.append("")

    for v_row in verses:
        v_num = v_row["verse"]
        para_tag = " [PARAGRAPH_START]" if v_row["paragraph_break"] else ""
        lines.append(f"[V{v_num}]{para_tag} ROOT: {v_row['raw_text']}")
        toks = tokens_by_verse.get(v_num, [])
        if toks:
            compact_toks = []
            for t in toks:
                parts = [t["surface"]]
                meta = []
                if t.get("lemma"):
                    meta.append(f"lem={t['lemma']}")
                if t.get("strongs"):
                    meta.append(t["strongs"])
                if t.get("morph"):
                    meta.append(f"m={t['morph']}")
                if t.get("syntax_role"):
                    meta.append(f"role={t['syntax_role']}")
                if meta:
                    parts.append(f"({', '.join(meta)})")
                compact_toks.append("".join(parts))
            lines.append(f"  PARSE: {' | '.join(compact_toks)}")

    return verses, "\n".join(lines)


def build_flavor_system_prompt(
    flavor: Dict[str, Any],
    target_language_name: str,
) -> str:
    axioms_bullets = "\n".join(f"  - {a}" for a in (flavor["axioms"] or []))
    forbidden_bullets = "\n".join(f"  - {f}" for f in (flavor["forbidden_patterns"] or []))
    glossary_items = "\n".join(
        f"  - {k} => {v}" for k, v in (flavor["glossary_rules"] or {}).items()
    )

    return (
        f"You are an expert ancient-language biblical translator producing the '{flavor['display_name']}' "
        f"({flavor['short_code']}) edition in {target_language_name}.\n\n"
        f"TRADITION & PHILOSOPHY: {flavor['tradition_family']}\n"
        f"TARGET READING LEVEL: {flavor['target_reading_grade']}\n"
        f"CREED:\n{flavor['creed_summary']}\n\n"
        f"ENFORCEABLE AXIOMS:\n{axioms_bullets}\n\n"
        f"KEY LEXICAL / GLOSSARY AXIOMS (adapt naturally if target language is not English):\n{glossary_items}\n\n"
        f"FORBIDDEN PATTERNS:\n{forbidden_bullets}\n\n"
        "SOURCE-GROUNDED TRANSLATION DISCIPLINE:\n"
        "  - Translate freshly and directly from the supplied root Greek/Hebrew text and morphological/lexical parse according to your Flavor Creed and Axioms.\n"
        "  - When plain, natural English connectors and words ('but', 'yet', 'and', 'so', 'not', 'only', 'for', 'especially') are the clearest rendering of the root syntax, write them directly and unhesitatingly—never swerve into awkward substitutes, foreign words, or mid-sentence self-corrections.\n"
        "  - Complete all translation deliberation inside thinking steps before emitting JSON—never emit draft fragments or corrupted tokens.\n"
        "  - Output ONLY pure scripture text per verse [V#] in JSON—never include verse numbers inside the text string, "
        "and never add commentary, footnotes, or explanations."
    )


def compute_run_costs(
    model_id: str,
    input_tokens: int,
    cached_tokens: int,
    thought_tokens: int,
    output_tokens: int,
    total_tokens: int,
) -> Tuple[Decimal, Decimal]:
    """Compute exact standard USD and 50%-discounted Batch/Flex USD from PostgreSQL cost_rates."""
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM cost_rates WHERE model_id = %s", (model_id,))
            rate = cur.fetchone()
            if not rate:
                return Decimal("0"), Decimal("0")

    uncached_in = max(0, input_tokens - cached_tokens)
    # Gemini bills thinking tokens at the output rate. Ensure thought tokens are counted exactly once.
    derived_gen = max(0, total_tokens - input_tokens) if total_tokens >= input_tokens else 0
    billable_out = max(output_tokens, derived_gen, output_tokens + thought_tokens if derived_gen == 0 else derived_gen)

    in_cost = (Decimal(uncached_in) / Decimal(1_000_000)) * rate["input_per_1m_usd"]
    cache_cost = (Decimal(cached_tokens) / Decimal(1_000_000)) * rate["cached_per_1m_usd"]
    out_cost = (Decimal(billable_out) / Decimal(1_000_000)) * rate["output_per_1m_usd"]

    standard_usd = in_cost + cache_cost + out_cost
    batch_usd = standard_usd * rate["batch_discount_factor"]
    return standard_usd.quantize(Decimal("0.000001")), batch_usd.quantize(Decimal("0.000001"))


def evaluate_with_decisions_api(
    flavor: Dict[str, Any],
    source_verses: List[Dict[str, Any]],
    translated_map: Dict[int, str],
    target_language_name: str,
    max_verses_per_call: int = 60,
) -> Tuple[Dict[int, Dict[str, float]], int, Decimal]:
    """
    Use `gemini-decision-2` (v1beta Decisions API, 0 output tokens, $0.10/1M input tokens)
    to score every verse in the chapter for Creed adherence and on-topic fidelity.
    Chunks chapters exceeding `max_verses_per_call` (e.g. Psalm 78 or 176-verse Psalm 119)
    into bounded windows of at most 120 questions per request.
    """
    from google import genai

    client = genai.Client(http_options={"api_version": "v1beta"})

    header_lines = [
        f"FLAVOR: {flavor['display_name']} ({flavor['tradition_family']})",
        f"TARGET LANGUAGE: {target_language_name}",
        f"CREED: {flavor['creed_summary']}",
        "AXIOMS: " + " | ".join(flavor["axioms"] or []),
        "GLOSSARY: " + json.dumps(flavor["glossary_rules"] or {}, ensure_ascii=False),
        "",
        "VERSES TO EVALUATE (ROOT vs CANDIDATE TRANSLATION):",
    ]

    total_in_toks = 0
    total_dec_cost = Decimal("0")
    per_verse: Dict[int, Dict[str, float]] = {}

    step = max(1, max_verses_per_call)
    for start_idx in range(0, len(source_verses), step):
        chunk = source_verses[start_idx : start_idx + step]
        shared_lines = list(header_lines)
        questions: Dict[str, Any] = {}
        for sv in chunk:
            v = sv["verse"]
            cand = translated_map.get(v, "")
            shared_lines.append(f"[V{v}] ROOT: {sv['raw_text']}\n[V{v}] CANDIDATE: {cand}")
            questions[f"v{v}_creed"] = {
                "type": "score",
                "instructions": (
                    f"Rate how faithfully [V{v}] CANDIDATE obeys the FLAVOR CREED, AXIOMS, and GLOSSARY "
                    f"while accurately translating [V{v}] ROOT."
                ),
                "criteria": [
                    "Mistranslates root meaning or directly violates flavor creed",
                    "Accurate root meaning but generic style ignoring flavor axioms",
                    "Follows both root manuscript and flavor axioms well",
                    "Exemplary root fidelity and unmistakable adherence to this flavor's creed",
                ],
            }
            questions[f"v{v}_topic"] = {
                "type": "noul",
                "instructions": (
                    f"Does [V{v}] CANDIDATE translate all and only the scripture content of [V{v}] ROOT "
                    "without hallucinated commentary or missing clauses?"
                ),
            }

        res = client.decisions.create(
            model="gemini-decision-2",
            input="\n".join(shared_lines),
            questions=questions,
        )

        in_toks = getattr(res.usage, "total_input_tokens", 0) or 0
        total_in_toks += in_toks
        total_dec_cost += ((Decimal(in_toks) / Decimal(1_000_000)) * Decimal("0.10")).quantize(Decimal("0.000001"))

        answers = res.answers or {}
        for sv in chunk:
            v = sv["verse"]
            c_ans = answers.get(f"v{v}_creed")
            t_ans = answers.get(f"v{v}_topic")
            per_verse[v] = {
                "creed_score": float(getattr(c_ans, "score", 0.0) or 0.0),
                "creed_confidence": float(getattr(c_ans, "confidence", 0.0) or 0.0),
                "on_topic_prob": float(getattr(t_ans, "noul", 0.0) or 0.0),
            }

    return per_verse, total_in_toks, total_dec_cost.quantize(Decimal("0.000001"))


def translate_chapter(
    book_id: str | int,
    chapter: int,
    flavor_slug: str,
    model_id: str = "gemini-4-carbon",
    thinking_level: Optional[str] = None,
    target_language_code: str = "en",
    target_language_name: str = "Modern English",
    evaluate_decisions: bool = True,
    verse_start: Optional[int] = None,
    verse_end: Optional[int] = None,
    service_tier: str = "standard",
) -> Dict[str, Any]:
    """Run blind root-text translation for one chapter or verse range + flavor + Gemini model and persist telemetry."""
    if not (os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY")):
        raise RuntimeError(
            "GEMINI_API_KEY is not set. Add GEMINI_API_KEY=... to .env before calling live Gemini API runs."
        )

    from google import genai

    book = resolve_book(book_id)
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM flavors WHERE slug = %s", (flavor_slug,))
            flavor = cur.fetchone()
            if not flavor:
                raise KeyError(f"Unknown flavor slug: {flavor_slug}")

    edition_code = flavor["source_edition_nt"] if book.testament == "NT" else flavor["source_edition_ot"]
    source_verses, blind_payload = fetch_blind_chapter_packet(
        book, chapter, edition_code, verse_start=verse_start, verse_end=verse_end
    )
    sys_prompt = build_flavor_system_prompt(flavor, target_language_name)
    resolved_thinking = normalize_thinking_level(model_id, thinking_level)
    prompt_hash = hashlib.sha256((sys_prompt + "\n" + blind_payload).encode("utf-8")).hexdigest()[:16]

    effective_tier = service_tier if service_tier in ("standard", "flex") else "standard"
    if effective_tier == "flex":
        client = genai.Client(http_options={"api_version": "v1beta", "timeout": 900_000})
    else:
        client = genai.Client()

    t0 = time.perf_counter()
    interaction = None
    max_attempts = 5 if effective_tier == "flex" else 3
    for attempt in range(max_attempts):
        try:
            create_kwargs: Dict[str, Any] = {
                "model": model_id,
                "system_instruction": sys_prompt,
                "input": blind_payload,
                "generation_config": {"thinking_level": resolved_thinking},
                "response_format": {
                    "type": "text",
                    "mime_type": "application/json",
                    "schema": ChapterTranslationOutput.model_json_schema(),
                },
            }
            if effective_tier == "flex":
                create_kwargs["service_tier"] = "flex"
            interaction = client.interactions.create(**create_kwargs)
            break
        except Exception as exc:  # noqa: BLE001
            err_s = str(exc)
            if attempt < (max_attempts - 1) and any(
                code in err_s
                for code in (
                    "429",
                    "503",
                    "UNAVAILABLE",
                    "RESOURCE_EXHAUSTED",
                    "DEADLINE_EXCEEDED",
                    " timed out",
                    "Timeout",
                    "Server disconnected",
                    "Connection reset",
                    "nodename nor servname",
                    "recitation",
                )
            ):
                time.sleep(min(32.0, 3.5 * (2 ** attempt)))
                continue
            raise
    latency_ms = int((time.perf_counter() - t0) * 1000)

    parsed = ChapterTranslationOutput.model_validate_json(interaction.output_text)
    raw_translated_map: Dict[int, str] = {}
    prev_ended_sentence = True
    for item in sorted(parsed.verses, key=lambda x: x.v):
        v_txt = item.text.strip()
        if item.v == 1 or prev_ended_sentence:
            v_txt = _capitalize_leading_alpha(v_txt)
        raw_translated_map[item.v] = v_txt
        r_trimmed = v_txt.rstrip()
        if r_trimmed.endswith(("'", "’")):
            prev_ended_sentence = False
        else:
            prev_ended_sentence = r_trimmed.rstrip("\"”)] ").endswith((".", "!", "?"))
    translated_map = apply_tradition_brackets(book.code, chapter, flavor_slug, raw_translated_map)

    # Ensure every source verse was returned
    missing = [sv["verse"] for sv in source_verses if sv["verse"] not in translated_map]
    if missing:
        raise ValueError(f"Model omitted verses {missing} in {book.code} {chapter} ({flavor_slug})")

    usage = interaction.usage
    in_toks = (getattr(usage, "total_input_tokens", 0) if usage else 0) or 0
    cached_toks = (getattr(usage, "total_cached_tokens", 0) if usage else 0) or 0
    thought_toks = (getattr(usage, "total_thought_tokens", 0) if usage else 0) or 0
    out_toks = (getattr(usage, "total_output_tokens", 0) if usage else 0) or 0
    tot_toks = (getattr(usage, "total_tokens", 0) if usage else 0) or (in_toks + out_toks + thought_toks)

    std_cost, batch_cost = compute_run_costs(
        model_id, in_toks, cached_toks, thought_toks, out_toks, tot_toks
    )

    eval_scores: Dict[int, Dict[str, float]] = {}
    dec_toks = 0
    dec_cost = Decimal("0")
    avg_creed: Optional[float] = None
    avg_conf: Optional[float] = None

    if evaluate_decisions:
        eval_scores, dec_toks, dec_cost = evaluate_with_decisions_api(
            flavor, source_verses, translated_map, target_language_name
        )
        if eval_scores:
            avg_creed = round(sum(x["creed_score"] for x in eval_scores.values()) / len(eval_scores), 3)
            avg_conf = round(sum(x["creed_confidence"] for x in eval_scores.values()) / len(eval_scores), 3)

    actual_v_start = source_verses[0]["verse"]
    actual_v_end = source_verses[-1]["verse"]

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                INSERT INTO translation_runs (
                    flavor_slug, target_language_code, target_language_name,
                    model_id, thinking_level, service_tier, source_edition_code,
                    book_number, chapter, verse_start, verse_end, verse_count, blind_root_mode, status,
                    input_tokens, cached_tokens, thought_tokens, output_tokens, total_tokens,
                    standard_cost_usd, batch_cost_usd,
                    decision_input_tokens, decision_cost_usd,
                    avg_creed_score, avg_creed_confidence,
                    latency_ms, interaction_id, prompt_hash
                ) VALUES (
                    %s, %s, %s,
                    %s, %s, %s, %s,
                    %s, %s, %s, %s, %s, TRUE, 'completed',
                    %s, %s, %s, %s, %s,
                    %s, %s,
                    %s, %s,
                    %s, %s,
                    %s, %s, %s
                )
                RETURNING id
                """,
                (
                    flavor_slug, target_language_code, target_language_name,
                    model_id, resolved_thinking, effective_tier, edition_code,
                    book.number, chapter, actual_v_start, actual_v_end, len(source_verses),
                    in_toks, cached_toks, thought_toks, out_toks, tot_toks,
                    std_cost, batch_cost,
                    dec_toks, dec_cost,
                    avg_creed, avg_conf,
                    latency_ms, getattr(interaction, "id", None), prompt_hash,
                ),
            )
            run_id = cur.fetchone()["id"]

            for sv in source_verses:
                v = sv["verse"]
                sc = eval_scores.get(v, {})
                cur.execute(
                    """
                    INSERT INTO translated_verses (
                        run_id, flavor_slug, target_language_code, model_id,
                        book_number, chapter, verse, translated_text,
                        creed_score, creed_confidence, on_topic_prob
                    ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
                    """,
                    (
                        run_id, flavor_slug, target_language_code, model_id,
                        book.number, chapter, v, translated_map[v],
                        sc.get("creed_score"), sc.get("creed_confidence"), sc.get("on_topic_prob"),
                    ),
                )
        conn.commit()

    return {
        "run_id": run_id,
        "book": book.code,
        "chapter": chapter,
        "flavor": flavor_slug,
        "model": model_id,
        "thinking_level": resolved_thinking,
        "verses": len(source_verses),
        "input_tokens": in_toks,
        "thought_tokens": thought_toks,
        "output_tokens": out_toks,
        "standard_cost_usd": float(std_cost),
        "batch_cost_usd": float(batch_cost),
        "billed_cost_usd": float(batch_cost if effective_tier == "flex" else std_cost) + float(dec_cost),
        "service_tier": effective_tier,
        "decision_cost_usd": float(dec_cost),
        "avg_creed_score": avg_creed,
        "latency_ms": latency_ms,
    }


def translate_book(
    book_id: str | int,
    flavors: Optional[List[str]] = None,
    model_id: str = "gemini-4-carbon",
    thinking_level: str = "medium",
    service_tier: str = "flex",
    target_language_code: str = "en",
    target_language_name: str = "Modern English",
    evaluate_decisions: bool = True,
    force: bool = False,
    max_workers: int = 6,
    chapters: Optional[List[int]] = None,
) -> List[Dict[str, Any]]:
    """Translate an entire Bible book (or selected `chapters`) across requested flavor(s) in parallel."""
    book = resolve_book(book_id)

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT chapter_count FROM books WHERE book_number = %s", (book.number,))
            ch_count = cur.fetchone()["chapter_count"]
            target_chapters = [c for c in (chapters or list(range(1, ch_count + 1))) if 1 <= c <= ch_count]

            cur.execute("SELECT slug, source_edition_nt, source_edition_ot FROM flavors ORDER BY sort_order")
            all_flavor_rows = cur.fetchall()
            flavor_editions = {
                r["slug"]: (r["source_edition_nt"] if book.testament == "NT" else r["source_edition_ot"])
                for r in all_flavor_rows
            }
            if flavors:
                target_flavors = flavors
            else:
                target_flavors = [ACTIVE_DEFAULT_FLAVOR]

            done_chapters: set[Tuple[int, str]] = set()
            if not force:
                needed_editions = list({flavor_editions.get(fl, "SRGNT" if book.testament == "NT" else "WLC") for fl in target_flavors})
                expected_by_ed_ch: Dict[Tuple[str, int], int] = {}
                for ed_code in needed_editions:
                    eff_rows = fetch_effective_source_verses_for_book(cur, ed_code, book)
                    for (c_num, _v_num) in eff_rows:
                        expected_by_ed_ch[(ed_code, c_num)] = expected_by_ed_ch.get((ed_code, c_num), 0) + 1

                for ch in target_chapters:
                    cur.execute(
                        """
                        SELECT flavor_slug, COUNT(DISTINCT verse) AS covered
                        FROM v_latest_translations
                        WHERE book_number = %s AND chapter = %s
                          AND model_id = %s AND target_language_code = %s
                        GROUP BY flavor_slug
                        """,
                        (book.number, ch, model_id, target_language_code),
                    )
                    for r in cur.fetchall():
                        fl_ed = flavor_editions.get(r["flavor_slug"], "SRGNT" if book.testament == "NT" else "WLC")
                        expected_v = expected_by_ed_ch.get((fl_ed, ch), 0)
                        if expected_v > 0 and r["covered"] >= expected_v:
                            done_chapters.add((ch, r["flavor_slug"]))

    jobs = [
        (ch, fl)
        for ch in target_chapters
        for fl in target_flavors
        if (ch, fl) not in done_chapters
    ]
    if not jobs:
        return []

    results: List[Dict[str, Any]] = []
    failed_jobs: List[Tuple[int, str, str]] = []
    total_jobs = len(jobs)

    def _run_pool(pending: List[Tuple[int, str]], workers: int) -> List[Tuple[int, str, str]]:
        failures: List[Tuple[int, str, str]] = []
        with ThreadPoolExecutor(max_workers=workers) as pool:
            futs = {
                pool.submit(
                    translate_chapter,
                    book_id=book.code,
                    chapter=ch,
                    flavor_slug=fl,
                    model_id=model_id,
                    thinking_level=thinking_level,
                    target_language_code=target_language_code,
                    target_language_name=target_language_name,
                    evaluate_decisions=evaluate_decisions,
                    service_tier=service_tier,
                ): (ch, fl)
                for (ch, fl) in pending
            }
            for fut in as_completed(futs):
                ch, fl = futs[fut]
                try:
                    res = fut.result()
                    results.append(res)
                    creed_s = f"{res['avg_creed_score']:.2f}/3" if res.get("avg_creed_score") is not None else "—"
                    print(
                        f"  [{len(results)}/{total_jobs}] {book.code} {ch} ({fl}) · "
                        f"{res.get('verses', 0)}v · ${res.get('billed_cost_usd', 0.0):.4f} · creed={creed_s} · {res.get('latency_ms', 0)/1000:.1f}s",
                        flush=True,
                    )
                except Exception as exc:  # noqa: BLE001
                    print(f"  [WARN] {book.code} {ch} ({fl}) failed pass: {exc}", flush=True)
                    failures.append((ch, fl, str(exc)))
        return failures

    remaining = list(jobs)
    for round_idx in range(4):
        if not remaining:
            break
        if round_idx > 0:
            print(
                f"  [RETRY wave {round_idx}/3] Waiting 25s then retrying {len(remaining)} chapter(s) for {book.code}...",
                flush=True,
            )
            time.sleep(25.0)
        workers_for_round = max_workers if round_idx == 0 else min(6, max_workers)
        failed_tuples = _run_pool(remaining, workers_for_round)
        remaining = [(ch, fl) for (ch, fl, _) in failed_tuples]

    if remaining:
        raise RuntimeError(f"Failed chapters in {book.code} after 4 waves: {remaining}")

    results.sort(key=lambda r: (r["chapter"], r["flavor"]))
    return results


def translate_books_parallel(
    book_ids: List[str | int],
    flavors: Optional[List[str]] = None,
    model_id: str = "gemini-4-carbon",
    thinking_level: str = "medium",
    service_tier: str = "flex",
    target_language_code: str = "en",
    target_language_name: str = "Modern English",
    evaluate_decisions: bool = True,
    force: bool = False,
    max_workers: int = 24,
) -> List[Dict[str, Any]]:
    """Pool chapters across multiple books into a single concurrent worker pool (ideal for 50%-off Flex queues)."""
    books = [resolve_book(b) for b in book_ids]
    target_flavors = flavors or [ACTIVE_DEFAULT_FLAVOR]

    jobs: List[Tuple[str, int, str]] = []
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT slug, source_edition_nt, source_edition_ot FROM flavors ORDER BY sort_order")
            all_fl = cur.fetchall()
            for book in books:
                cur.execute("SELECT chapter_count FROM books WHERE book_number = %s", (book.number,))
                ch_count = cur.fetchone()["chapter_count"]
                flavor_editions = {
                    r["slug"]: (r["source_edition_nt"] if book.testament == "NT" else r["source_edition_ot"])
                    for r in all_fl
                }
                done_chapters: set[Tuple[int, str]] = set()
                if not force:
                    needed_eds = list({flavor_editions.get(fl, "SRGNT" if book.testament == "NT" else "WLC") for fl in target_flavors})
                    expected_by_ed_ch: Dict[Tuple[str, int], int] = {}
                    for ed_code in needed_eds:
                        for (c_num, _v_num) in fetch_effective_source_verses_for_book(cur, ed_code, book):
                            expected_by_ed_ch[(ed_code, c_num)] = expected_by_ed_ch.get((ed_code, c_num), 0) + 1
                    for ch in range(1, ch_count + 1):
                        cur.execute(
                            """
                            SELECT flavor_slug, COUNT(DISTINCT verse) AS covered
                            FROM v_latest_translations
                            WHERE book_number = %s AND chapter = %s
                              AND model_id = %s AND target_language_code = %s
                            GROUP BY flavor_slug
                            """,
                            (book.number, ch, model_id, target_language_code),
                        )
                        for r in cur.fetchall():
                            fl_ed = flavor_editions.get(r["flavor_slug"], "SRGNT" if book.testament == "NT" else "WLC")
                            exp_v = expected_by_ed_ch.get((fl_ed, ch), 0)
                            if exp_v > 0 and r["covered"] >= exp_v:
                                done_chapters.add((ch, r["flavor_slug"]))
                for ch in range(1, ch_count + 1):
                    for fl in target_flavors:
                        if (ch, fl) not in done_chapters:
                            jobs.append((book.code, ch, fl))

    if not jobs:
        return []

    total_jobs = len(jobs)
    results: List[Dict[str, Any]] = []
    remaining = list(jobs)

    for round_idx in range(4):
        if not remaining:
            break
        if round_idx > 0:
            print(f"  [RETRY wave {round_idx}/3] Waiting 25s then retrying {len(remaining)} chapter(s)...", flush=True)
            time.sleep(25.0)
        workers = max_workers if round_idx == 0 else min(8, max_workers)
        next_remaining: List[Tuple[str, int, str]] = []
        with ThreadPoolExecutor(max_workers=workers) as pool:
            futs = {
                pool.submit(
                    translate_chapter,
                    book_id=b_code,
                    chapter=ch,
                    flavor_slug=fl,
                    model_id=model_id,
                    thinking_level=thinking_level,
                    target_language_code=target_language_code,
                    target_language_name=target_language_name,
                    evaluate_decisions=evaluate_decisions,
                    service_tier=service_tier,
                ): (b_code, ch, fl)
                for (b_code, ch, fl) in remaining
            }
            for fut in as_completed(futs):
                b_code, ch, fl = futs[fut]
                try:
                    res = fut.result()
                    results.append(res)
                    creed_s = f"{res['avg_creed_score']:.2f}/3" if res.get("avg_creed_score") is not None else "—"
                    print(
                        f"  [{len(results)}/{total_jobs}] {b_code} {ch} ({fl}) · "
                        f"{res.get('verses', 0)}v · ${res.get('billed_cost_usd', 0.0):.4f} · creed={creed_s} · {res.get('latency_ms', 0)/1000:.1f}s",
                        flush=True,
                    )
                except Exception as exc:  # noqa: BLE001
                    print(f"  [WARN] {b_code} {ch} ({fl}) failed wave {round_idx + 1}: {exc}", flush=True)
                    next_remaining.append((b_code, ch, fl))
        remaining = next_remaining

    if remaining:
        raise RuntimeError(f"Failed chapters after 4 waves: {remaining}")
    return results


ARENA_MODELS = [
    "gemini-4-carbon",
]

ALL_ARENA_MODELS = [
    "gemini-4-carbon",
    "gemini-helium",
    "gemini-4-neon",
    "gemini-3.5-flash-lite",
]


def run_arena_passage_matrix(
    passage_slug: str,
    models: Optional[List[str]] = None,
    flavors: Optional[List[str]] = None,
    thinking_level: Optional[str] = None,
    evaluate_decisions: bool = True,
    force: bool = False,
    max_workers: int = 6,
) -> List[Dict[str, Any]]:
    """Run (or complete missing cells of) a famous benchmark passage across 6 flavors × 4 models in parallel."""
    target_models = models or ARENA_MODELS

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM benchmark_passages WHERE slug = %s", (passage_slug,))
            passage = cur.fetchone()
            if not passage:
                raise KeyError(f"Unknown benchmark passage: {passage_slug}")

            if flavors:
                target_flavors = flavors
            else:
                cur.execute("SELECT slug FROM flavors ORDER BY sort_order")
                target_flavors = [r["slug"] for r in cur.fetchall()]

            existing_pairs: set[Tuple[str, str]] = set()
            if not force:
                cur.execute(
                    """
                    SELECT flavor_slug, model_id, COUNT(DISTINCT verse) AS covered
                    FROM v_latest_translations
                    WHERE book_number = %s AND chapter = %s
                      AND verse BETWEEN %s AND %s
                      AND target_language_code = 'en'
                    GROUP BY flavor_slug, model_id
                    """,
                    (
                        passage["book_number"],
                        passage["chapter"],
                        passage["verse_start"],
                        passage["verse_end"],
                    ),
                )
                expected_len = passage["verse_end"] - passage["verse_start"] + 1
                for r in cur.fetchall():
                    if r["covered"] >= expected_len:
                        existing_pairs.add((r["flavor_slug"], r["model_id"]))

    jobs: List[Tuple[str, str]] = [
        (fl, m)
        for m in target_models
        for fl in target_flavors
        if (fl, m) not in existing_pairs
    ]
    if not jobs:
        return []

    results: List[Dict[str, Any]] = []
    with ThreadPoolExecutor(max_workers=max_workers) as pool:
        future_map = {
            pool.submit(
                translate_chapter,
                book_id=passage["book_number"],
                chapter=passage["chapter"],
                flavor_slug=fl,
                model_id=m,
                thinking_level=thinking_level,
                target_language_code="en",
                target_language_name="Modern English",
                evaluate_decisions=evaluate_decisions,
                verse_start=passage["verse_start"],
                verse_end=passage["verse_end"],
            ): (fl, m)
            for (fl, m) in jobs
        }
        for fut in as_completed(future_map):
            results.append(fut.result())

    return results
