"""FastAPI backend for the OpenBible Side-by-Side Reader & Cost Telemetry Bench."""

from __future__ import annotations
import os
from decimal import Decimal
from pathlib import Path
from typing import Any, Dict, List, Optional

from dotenv import dotenv_values
from fastapi import FastAPI, HTTPException, Query, Request
from fastapi.responses import FileResponse, Response
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field

from .canon import BY_NUMBER, resolve_book
from .db import PROJECT_ROOT, get_conn
from .esv_live import clear_esv_cache, fetch_esv_chapter_live, is_esv_configured
from .export import export_flavor_data, format_as_json, format_as_txt, format_as_usfm
from .pipeline import (
    ACTIVE_DEFAULT_FLAVOR,
    ALL_ARENA_MODELS,
    ARENA_MODELS,
    SUPPORTED_THINKING_LEVELS,
    get_srgnt_overlay_ranges,
    run_arena_passage_matrix,
    translate_chapter,
)

STATIC_DIR = Path(__file__).resolve().parent / "static"
WEB_DIST_DIR = PROJECT_ROOT / "web" / "dist"


def _load_dotenv_nonempty(env_path: Path | None = None) -> None:
    """Load non-empty keys from .env without wiping existing non-empty environment variables."""
    target = env_path if env_path is not None else (PROJECT_ROOT / ".env")
    if not target.exists():
        return
    for key, val in dotenv_values(target).items():
        if val and not os.environ.get(key):
            os.environ[key] = val


_load_dotenv_nonempty()

app = FastAPI(title="AIB · Axiom Interpretive Bible Reader & Cost Bench", version="0.1.0")
app.mount("/static", StaticFiles(directory=str(STATIC_DIR)), name="static")
if WEB_DIST_DIR.exists():
    app.mount("/site", StaticFiles(directory=str(WEB_DIST_DIR), html=True), name="public_site")


class TranslateRequest(BaseModel):
    book: str = Field(description="Book code, e.g. PHM, PHP, JHN, GEN")
    chapter: int = Field(ge=1)
    flavors: List[str] = Field(min_length=1)
    models: List[str] = Field(default_factory=lambda: ["gemini-helium"])
    thinking_level: Optional[str] = None
    target_language_code: str = "en"
    target_language_name: str = "Modern English"
    evaluate_decisions: bool = True


class ApiKeysUpdateRequest(BaseModel):
    gemini_api_key: Optional[str] = None
    esv_api_key: Optional[str] = None


def _validate_api_key_value(field_name: str, raw_value: str) -> str:
    if any(ch in raw_value for ch in ("\r", "\n", "\x00")):
        raise HTTPException(status_code=400, detail=f"{field_name} must not contain newline or null characters.")
    cleaned = raw_value.strip()
    if any(ch.isspace() for ch in cleaned):
        raise HTTPException(status_code=400, detail=f"{field_name} must not contain internal whitespace.")
    return cleaned


def _upsert_dotenv_key(env_path: Path, key: str, value: str) -> None:
    if any(ch in key or ch in value for ch in ("\r", "\n", "\x00")):
        raise ValueError("Environment key/value must not contain newline or null characters.")
    lines = env_path.read_text(encoding="utf-8").splitlines() if env_path.exists() else []
    updated = False
    out_lines = []
    for line in lines:
        if line.strip().startswith(f"{key}="):
            out_lines.append(f"{key}={value}")
            updated = True
        else:
            out_lines.append(line)
    if not updated:
        out_lines.append(f"{key}={value}")
    env_path.write_text("\n".join(out_lines) + "\n", encoding="utf-8")
    os.chmod(env_path, 0o600)


@app.post("/api/keys")
def update_local_api_keys(req: ApiKeysUpdateRequest, request: Request) -> Dict[str, Any]:
    """Save GEMINI_API_KEY and/or ESV_API_KEY to local .env from loopback UI without restarting."""
    client_host = (request.client.host if request.client else "")
    if client_host not in ("127.0.0.1", "::1", "localhost", "testclient"):
        raise HTTPException(status_code=403, detail="Key configuration is restricted to local loopback.")

    env_path = PROJECT_ROOT / ".env"
    if req.gemini_api_key is not None:
        clean_g = _validate_api_key_value("gemini_api_key", req.gemini_api_key)
        if clean_g:
            os.environ["GEMINI_API_KEY"] = clean_g
            _upsert_dotenv_key(env_path, "GEMINI_API_KEY", clean_g)
    if req.esv_api_key is not None:
        clean_e = _validate_api_key_value("esv_api_key", req.esv_api_key)
        if clean_e:
            os.environ["ESV_API_KEY"] = clean_e
            _upsert_dotenv_key(env_path, "ESV_API_KEY", clean_e)
            clear_esv_cache()

    return {
        "api_key_configured": bool(os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY")),
        "esv_api_configured": is_esv_configured(),
    }


@app.get("/")
def index() -> FileResponse:
    return FileResponse(STATIC_DIR / "index.html")


@app.get("/arena")
def arena_page() -> FileResponse:
    return FileResponse(STATIC_DIR / "arena.html")


@app.get("/api/meta")
def get_meta() -> Dict[str, Any]:
    """Return all canonical books, 6 flavor creeds, reference versions, models, and chapters with translations."""
    _load_dotenv_nonempty()
    api_key_configured = bool(os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY"))

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT book_number, code, name, testament, chapter_count, verse_count FROM books ORDER BY book_number"
            )
            books = cur.fetchall()

            cur.execute("SELECT * FROM flavors ORDER BY sort_order, slug")
            flavors = cur.fetchall()

            cur.execute("SELECT code, name, language, license, is_private FROM reference_versions ORDER BY is_private, code")
            references = cur.fetchall()

            cur.execute("SELECT code, name, language, testament, license FROM source_editions ORDER BY code")
            sources = cur.fetchall()

            cur.execute(
                """
                SELECT model_id, display_name, tier, input_per_1m_usd, output_per_1m_usd,
                       cached_per_1m_usd, batch_discount_factor, supports_free_tier, notes
                FROM cost_rates
                ORDER BY input_per_1m_usd DESC, model_id
                """
            )
            models = cur.fetchall()

            cur.execute(
                """
                SELECT DISTINCT b.code AS book_code, b.name AS book_name, tr.book_number, tr.chapter,
                       tr.target_language_code, COUNT(DISTINCT tr.flavor_slug) AS flavor_count,
                       ARRAY_AGG(DISTINCT tr.model_id) AS models_available
                FROM translation_runs tr
                JOIN books b ON b.book_number = tr.book_number
                WHERE tr.status = 'completed'
                GROUP BY b.code, b.name, tr.book_number, tr.chapter, tr.target_language_code
                ORDER BY tr.book_number, tr.chapter
                """
            )
            translated_chapters = cur.fetchall()

    return {
        "api_key_configured": api_key_configured,
        "esv_api_configured": is_esv_configured(),
        "supported_thinking_levels": SUPPORTED_THINKING_LEVELS,
        "books": books,
        "flavors": flavors,
        "references": references,
        "sources": sources,
        "models": models,
        "translated_chapters": translated_chapters,
    }


@app.get("/api/chapter")
def get_chapter_comparison(
    book: str = Query("PHM"),
    chapter: int = Query(1, ge=1),
    lang: str = Query("en"),
    model: str = Query("latest"),
    include_tokens: bool = Query(True),
    include_esv: bool = Query(False),
) -> Dict[str, Any]:
    """Fetch aligned root manuscripts, all translated flavors, and all reference Bibles for one chapter."""
    _load_dotenv_nonempty()
    try:
        b_meta = resolve_book(book)
    except KeyError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc

    primary_root = "SRGNT" if b_meta.testament == "NT" else "WLC"

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT chapter_count, verse_count FROM books WHERE book_number = %s",
                (b_meta.number,),
            )
            bk_row = cur.fetchone()
            if not bk_row or chapter > bk_row["chapter_count"]:
                raise HTTPException(status_code=404, detail=f"{b_meta.name} has no chapter {chapter}")

            # 1. Source manuscript verses (SRGNT/BYZ_RP for NT, WLC for OT)
            cur.execute(
                """
                SELECT edition_code, verse, raw_text, paragraph_break
                FROM source_verses
                WHERE book_number = %s AND chapter = %s
                ORDER BY edition_code, verse
                """,
                (b_meta.number, chapter),
            )
            sources_by_ed: Dict[str, Dict[int, Dict[str, Any]]] = {}
            all_verse_nums: set[int] = set()
            for r in cur.fetchall():
                sources_by_ed.setdefault(r["edition_code"], {})[r["verse"]] = {
                    "text": r["raw_text"],
                    "paragraph_break": r["paragraph_break"],
                }
                all_verse_nums.add(r["verse"])

            # 2. Optional word-level tokens for interactive root lexical inspection
            tokens_by_verse: Dict[int, List[Dict[str, Any]]] = {}
            if include_tokens:
                cur.execute(
                    """
                    SELECT verse, token_index, surface, lemma, strongs, morph, pos, gloss, syntax_role
                    FROM source_tokens
                    WHERE edition_code = %s AND book_number = %s AND chapter = %s
                    ORDER BY verse, token_index
                    """,
                    (primary_root, b_meta.number, chapter),
                )
                for tok in cur.fetchall():
                    tokens_by_verse.setdefault(tok["verse"], []).append(tok)

            # Overlay MACULA_GREEK root & tokens on SRGNT Gospel pericopes (e.g. Mark 16:9-20, John 7:53-8:11)
            bracketed_ranges: List[Dict[str, Any]] = []
            if primary_root == "SRGNT":
                for (ov_start, ov_end, is_bracketed) in get_srgnt_overlay_ranges(b_meta.code, chapter):
                    bracketed_ranges.append({"verse_start": ov_start, "verse_end": ov_end, "bracketed": is_bracketed})
                    for v_num, mac_obj in (sources_by_ed.get("MACULA_GREEK") or {}).items():
                        if ov_start <= v_num <= ov_end:
                            sources_by_ed.setdefault("SRGNT", {})[v_num] = mac_obj
                            all_verse_nums.add(v_num)
                    if include_tokens:
                        cur.execute(
                            """
                            SELECT verse, token_index, surface, lemma, strongs, morph, pos, gloss, syntax_role
                            FROM source_tokens
                            WHERE edition_code = 'MACULA_GREEK'
                              AND book_number = %s AND chapter = %s AND verse BETWEEN %s AND %s
                            ORDER BY verse, token_index
                            """,
                            (b_meta.number, chapter, ov_start, ov_end),
                        )
                        ov_toks: Dict[int, List[Dict[str, Any]]] = {}
                        for tok in cur.fetchall():
                            ov_toks.setdefault(tok["verse"], []).append(tok)
                        tokens_by_verse.update(ov_toks)

            # 3. Reference Bibles (BSB, WEB, KJV, YLT + any private imported Bibles)
            cur.execute(
                """
                SELECT version_code, verse, text
                FROM reference_verses
                WHERE book_number = %s AND chapter = %s
                ORDER BY version_code, verse
                """,
                (b_meta.number, chapter),
            )
            refs_by_ver: Dict[str, Dict[int, str]] = {}
            for r in cur.fetchall():
                refs_by_ver.setdefault(r["version_code"], {})[r["verse"]] = r["text"]
                all_verse_nums.add(r["verse"])

            # 4. Translated AI Flavors
            if model == "latest" or model == "all":
                cur.execute(
                    """
                    SELECT DISTINCT ON (flavor_slug, verse)
                        flavor_slug, verse, model_id, thinking_level, source_edition_code,
                        translated_text, creed_score, creed_confidence, on_topic_prob, run_id, created_at
                    FROM v_latest_translations
                    WHERE book_number = %s AND chapter = %s AND target_language_code = %s
                    ORDER BY flavor_slug, verse, created_at DESC
                    """,
                    (b_meta.number, chapter, lang),
                )
            else:
                cur.execute(
                    """
                    SELECT flavor_slug, verse, model_id, thinking_level, source_edition_code,
                           translated_text, creed_score, creed_confidence, on_topic_prob, run_id, created_at
                    FROM v_latest_translations
                    WHERE book_number = %s AND chapter = %s AND target_language_code = %s AND model_id = %s
                    ORDER BY flavor_slug, verse
                    """,
                    (b_meta.number, chapter, lang, model),
                )

            flavors_by_slug: Dict[str, Dict[int, Dict[str, Any]]] = {}
            models_present: set[str] = set()
            for r in cur.fetchall():
                models_present.add(r["model_id"])
                all_verse_nums.add(r["verse"])
                flavors_by_slug.setdefault(r["flavor_slug"], {})[r["verse"]] = {
                    "text": r["translated_text"],
                    "model_id": r["model_id"],
                    "thinking_level": r["thinking_level"],
                    "source_edition_code": r["source_edition_code"],
                    "creed_score": float(r["creed_score"]) if r["creed_score"] is not None else None,
                    "creed_confidence": float(r["creed_confidence"]) if r["creed_confidence"] is not None else None,
                    "on_topic_prob": float(r["on_topic_prob"]) if r["on_topic_prob"] is not None else None,
                }

            # Also list all distinct models that have runs for this chapter
            cur.execute(
                """
                SELECT DISTINCT model_id
                FROM translation_runs
                WHERE book_number = %s AND chapter = %s AND target_language_code = %s AND status = 'completed'
                ORDER BY model_id
                """,
                (b_meta.number, chapter, lang),
            )
            chapter_models = [x["model_id"] for x in cur.fetchall()]

    esv_live: Dict[str, Any] = {"configured": is_esv_configured(), "verses": {}, "error": None}
    if include_esv and is_esv_configured():
        try:
            max_v = max(all_verse_nums) if all_verse_nums else 1
            esv_live["verses"] = fetch_esv_chapter_live(
                b_meta, chapter, bk_row["chapter_count"], max_v, bk_row["verse_count"]
            )
        except Exception as exc:  # noqa: BLE001
            esv_live["error"] = str(exc)

    return {
        "book": {
            "number": b_meta.number,
            "code": b_meta.code,
            "name": b_meta.name,
            "testament": b_meta.testament,
            "chapter_count": bk_row["chapter_count"],
        },
        "chapter": chapter,
        "language": lang,
        "active_default_flavor": ACTIVE_DEFAULT_FLAVOR,
        "primary_root_edition": primary_root,
        "pericope_overlays": bracketed_ranges,
        "chapter_models": chapter_models,
        "verses": sorted(all_verse_nums),
        "sources": sources_by_ed,
        "tokens": tokens_by_verse,
        "flavors": flavors_by_slug,
        "references": refs_by_ver,
        "esv_live": esv_live,
    }


@app.get("/api/costs")
def get_cost_telemetry() -> Dict[str, Any]:
    """Return actual Gemini run ledger, model rate table, and NT/OT/Whole-Bible cost projections."""
    # Baseline analytical token profile per verse when a model has 0 live API runs yet:
    # ~135 input tokens/verse (blind root text + morphology + system creed amortized over ~26 verses/chapter)
    # and ~145 output+thought tokens/verse at medium thinking.
    BASELINE_IN_PER_VERSE = Decimal("135")
    BASELINE_OUT_PER_VERSE = Decimal("145")
    NT_VERSES = Decimal("7957")
    OT_VERSES = Decimal("23145")
    ALL_VERSES = Decimal("31102")

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM v_cost_projections ORDER BY input_per_1m_usd DESC, model_id")
            projections = []
            for row in cur.fetchall():
                d = dict(row)
                if d["model_id"] in ("gemini-decision-2", "antigravity-carbon-seed"):
                    continue
                in_rate = Decimal(str(d["input_per_1m_usd"]))
                out_rate = Decimal(str(d["output_per_1m_usd"]))
                # Analytical baseline if no live paid API runs exist yet for this model
                std_per_verse = (
                    (BASELINE_IN_PER_VERSE / Decimal("1000000")) * in_rate
                    + (BASELINE_OUT_PER_VERSE / Decimal("1000000")) * out_rate
                )
                batch_per_verse = std_per_verse * Decimal("0.50")

                d["projection_basis"] = "empirical" if d["verses_translated"] > 0 else "analytical_estimate"
                if d["verses_translated"] == 0:
                    d["projected_1_nt_standard_usd"] = float((std_per_verse * NT_VERSES).quantize(Decimal("0.01")))
                    d["projected_1_nt_batch_usd"] = float((batch_per_verse * NT_VERSES).quantize(Decimal("0.01")))
                    d["projected_1_ot_batch_usd"] = float((batch_per_verse * OT_VERSES).quantize(Decimal("0.01")))
                    d["projected_1_full_bible_batch_usd"] = float((batch_per_verse * ALL_VERSES).quantize(Decimal("0.01")))
                    d["projected_6_flavors_full_bible_batch_usd"] = float(
                        (batch_per_verse * ALL_VERSES * Decimal("6")).quantize(Decimal("0.01"))
                    )
                else:
                    emp_batch_v = Decimal(str(d["projected_1_full_bible_batch_usd"])) / ALL_VERSES
                    d["projected_1_ot_batch_usd"] = float((emp_batch_v * OT_VERSES).quantize(Decimal("0.01")))
                projections.append(d)

            cur.execute(
                """
                SELECT tr.id, b.code AS book_code, b.name AS book_name, tr.chapter,
                       tr.flavor_slug, fl.short_code, tr.target_language_code,
                       tr.model_id, tr.thinking_level, tr.service_tier, tr.source_edition_code,
                       tr.verse_count, tr.input_tokens, tr.thought_tokens, tr.output_tokens,
                       tr.standard_cost_usd, tr.batch_cost_usd, tr.decision_cost_usd,
                       ROUND(
                           (CASE WHEN tr.service_tier IN ('flex', 'batch') THEN tr.batch_cost_usd ELSE tr.standard_cost_usd END)
                           + tr.decision_cost_usd,
                           6
                       ) AS billed_cost_usd,
                       tr.avg_creed_score, tr.latency_ms, tr.created_at
                FROM translation_runs tr
                JOIN books b ON b.book_number = tr.book_number
                JOIN flavors fl ON fl.slug = tr.flavor_slug
                ORDER BY tr.created_at DESC, tr.id DESC
                LIMIT 100
                """
            )
            recent_runs = cur.fetchall()

            cur.execute(
                """
                SELECT
                    COUNT(*) FILTER (WHERE COALESCE(interaction_id, '') != 'antigravity-local-seed') AS paid_api_runs,
                    COUNT(*) AS total_runs,
                    COALESCE(SUM(verse_count), 0) AS total_verses_generated,
                    COALESCE(SUM(total_tokens), 0) AS total_tokens,
                    COALESCE(
                        SUM(
                            (CASE WHEN service_tier IN ('flex', 'batch') THEN batch_cost_usd ELSE standard_cost_usd END)
                            + decision_cost_usd
                        ) FILTER (WHERE COALESCE(interaction_id, '') != 'antigravity-local-seed'),
                        0
                    ) AS total_billed_usd,
                    COALESCE(SUM(standard_cost_usd + decision_cost_usd), 0) AS total_standard_usd,
                    COALESCE(SUM(batch_cost_usd + decision_cost_usd), 0) AS total_batch_equiv_usd
                FROM translation_runs
                WHERE status = 'completed'
                """
            )
            totals = cur.fetchone()

    return {
        "totals": totals,
        "projections": projections,
        "recent_runs": recent_runs,
    }


@app.post("/api/translate")
def api_run_translation(req: TranslateRequest) -> Dict[str, Any]:
    """Trigger live Gemini API translation across requested flavors and models."""
    _load_dotenv_nonempty()
    if not (os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY")):
        raise HTTPException(
            status_code=400,
            detail="GEMINI_API_KEY is not set in .env yet. Add GEMINI_API_KEY=your_key to .env and restart the server.",
        )

    results = []
    for model_id in req.models:
        for flavor_slug in req.flavors:
            res = translate_chapter(
                book_id=req.book,
                chapter=req.chapter,
                flavor_slug=flavor_slug,
                model_id=model_id,
                thinking_level=req.thinking_level,
                target_language_code=req.target_language_code,
                target_language_name=req.target_language_name,
                evaluate_decisions=req.evaluate_decisions,
            )
            results.append(res)
    return {"completed": len(results), "runs": results}


@app.get("/api/export/{flavor_slug}")
def api_export_flavor(
    flavor_slug: str,
    fmt: str = Query("txt", pattern="^(txt|usfm|json)$"),
    lang: str = Query("en", pattern=r"^[A-Za-z0-9_-]{2,12}$"),
    book: Optional[str] = Query(None),
    model: Optional[str] = Query(None),
) -> Response:
    try:
        b_meta = resolve_book(book) if book else None
        payload = export_flavor_data(
            flavor_slug,
            target_language_code=lang,
            model_id=model,
            book_number=b_meta.number if b_meta else None,
        )
    except KeyError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc

    suffix = f"_{b_meta.code}" if b_meta else ""
    filename = f"{payload['flavor']['short_code']}_{lang}{suffix}.{fmt}"

    if fmt == "usfm":
        body = format_as_usfm(payload)
        media = "text/plain; charset=utf-8"
    elif fmt == "json":
        body = format_as_json(payload)
        media = "application/json; charset=utf-8"
    else:
        body = format_as_txt(payload)
        media = "text/plain; charset=utf-8"

    return Response(
        content=body,
        media_type=media,
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


class ArenaRunRequest(BaseModel):
    passage_slug: str
    models: Optional[List[str]] = None
    flavors: Optional[List[str]] = None
    thinking_level: Optional[str] = None
    evaluate_decisions: bool = True
    force: bool = False


class CustomPassageRequest(BaseModel):
    book: str
    chapter: int = Field(ge=1)
    verse_start: int = Field(ge=1)
    verse_end: int = Field(ge=1)
    subtitle: str = "Custom Benchmark Pericope"


class ArenaVoteRequest(BaseModel):
    passage_slug: str
    flavor_slug: str
    winner_model_id: str


@app.get("/api/arena/meta")
def get_arena_meta() -> Dict[str, Any]:
    """Return famous benchmark passages, 4 shootout models + empirical scorecard, 6 flavors, and votes."""
    _load_dotenv_nonempty()
    costs_summary = get_cost_telemetry()
    proj_by_model = {p["model_id"]: p for p in costs_summary["projections"]}

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM flavors ORDER BY sort_order, slug")
            flavors = cur.fetchall()
            flavor_count = len(flavors)

            cur.execute("SELECT * FROM benchmark_passages ORDER BY sort_order, slug")
            passages_raw = cur.fetchall()

            passages = []
            for p in passages_raw:
                d = dict(p)
                b_meta = BY_NUMBER[d["book_number"]]
                d["book_code"] = b_meta.code
                d["book_name"] = b_meta.name
                d["testament"] = b_meta.testament
                expected_v = d["verse_end"] - d["verse_start"] + 1
                cur.execute(
                    """
                    SELECT COUNT(*) AS done_cells FROM (
                        SELECT flavor_slug, model_id
                        FROM v_latest_translations
                        WHERE book_number = %s AND chapter = %s
                          AND verse BETWEEN %s AND %s
                          AND target_language_code = 'en'
                          AND model_id = ANY(%s)
                        GROUP BY flavor_slug, model_id
                        HAVING COUNT(DISTINCT verse) >= %s
                    ) sub
                    """,
                    (
                        d["book_number"],
                        d["chapter"],
                        d["verse_start"],
                        d["verse_end"],
                        ARENA_MODELS,
                        expected_v,
                    ),
                )
                d["completed_cells"] = cur.fetchone()["done_cells"]
                d["total_cells"] = flavor_count * len(ARENA_MODELS)
                passages.append(d)

            cur.execute("SELECT passage_slug, flavor_slug, winner_model_id FROM arena_votes")
            votes = cur.fetchall()
            wins_by_model: Dict[str, int] = {m: 0 for m in ALL_ARENA_MODELS}
            votes_map: Dict[str, Dict[str, str]] = {}
            for v in votes:
                votes_map.setdefault(v["passage_slug"], {})[v["flavor_slug"]] = v["winner_model_id"]
                if v["winner_model_id"] in wins_by_model:
                    wins_by_model[v["winner_model_id"]] += 1

            cur.execute(
                """
                SELECT model_id,
                       ROUND(AVG(avg_creed_score), 2) AS mean_creed_score,
                       ROUND(AVG(latency_ms), 0) AS mean_latency_ms
                FROM translation_runs
                WHERE status = 'completed'
                  AND COALESCE(interaction_id, '') != 'antigravity-local-seed'
                  AND model_id = ANY(%s)
                GROUP BY model_id
                """,
                (ALL_ARENA_MODELS,),
            )
            qual_by_model = {r["model_id"]: r for r in cur.fetchall()}

            cur.execute("SELECT book_number, code, name, testament, chapter_count FROM books ORDER BY book_number")
            books = cur.fetchall()

    scorecard = []
    for m_id in ALL_ARENA_MODELS:
        p = proj_by_model.get(m_id, {})
        q = qual_by_model.get(m_id, {})
        nt_1x_batch = float(p.get("projected_1_nt_batch_usd") or 0)
        scorecard.append({
            "model_id": m_id,
            "active_finalist": m_id in ARENA_MODELS,
            "display_name": p.get("display_name", m_id),
            "tier": p.get("tier", ""),
            "input_per_1m_usd": float(p.get("input_per_1m_usd") or 0),
            "output_per_1m_usd": float(p.get("output_per_1m_usd") or 0),
            "verses_translated": int(p.get("verses_translated") or 0),
            "actual_spend_usd": float(p.get("actual_spend_usd") or 0),
            "projected_6_flavors_nt_batch_usd": round(nt_1x_batch * 6, 2),
            "projected_6_flavors_full_bible_batch_usd": float(p.get("projected_6_flavors_full_bible_batch_usd") or 0),
            "projection_basis": p.get("projection_basis", "analytical_estimate"),
            "mean_creed_score": float(q["mean_creed_score"]) if q.get("mean_creed_score") is not None else None,
            "mean_latency_ms": int(q["mean_latency_ms"]) if q.get("mean_latency_ms") is not None else None,
            "wins": wins_by_model.get(m_id, 0),
        })

    return {
        "api_key_configured": bool(os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY")),
        "esv_api_configured": is_esv_configured(),
        "models": ARENA_MODELS,
        "all_models": ALL_ARENA_MODELS,
        "scorecard": scorecard,
        "flavors": flavors,
        "passages": passages,
        "votes": votes_map,
        "books": books,
    }


@app.get("/api/arena/passage/{passage_slug}")
def get_arena_passage_detail(
    passage_slug: str,
    include_esv: bool = Query(True),
) -> Dict[str, Any]:
    """Fetch full 6-flavor × 4-model translation matrix + Root + live ESV for one benchmark passage."""
    _load_dotenv_nonempty()

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM benchmark_passages WHERE slug = %s", (passage_slug,))
            passage = cur.fetchone()
            if not passage:
                raise HTTPException(status_code=404, detail=f"Unknown passage: {passage_slug}")

            b_meta = BY_NUMBER[passage["book_number"]]
            v_start, v_end = passage["verse_start"], passage["verse_end"]
            ch = passage["chapter"]
            primary_root = "SRGNT" if b_meta.testament == "NT" else "WLC"

            cur.execute("SELECT chapter_count, verse_count FROM books WHERE book_number = %s", (b_meta.number,))
            bk_row = cur.fetchone()

            cur.execute(
                """
                SELECT edition_code, verse, raw_text
                FROM source_verses
                WHERE book_number = %s AND chapter = %s AND verse BETWEEN %s AND %s
                ORDER BY edition_code, verse
                """,
                (b_meta.number, ch, v_start, v_end),
            )
            sources: Dict[str, Dict[int, str]] = {}
            for r in cur.fetchall():
                sources.setdefault(r["edition_code"], {})[r["verse"]] = r["raw_text"]

            cur.execute(
                """
                SELECT verse, token_index, surface, lemma, strongs, morph, pos, gloss, syntax_role
                FROM source_tokens
                WHERE edition_code = %s AND book_number = %s AND chapter = %s AND verse BETWEEN %s AND %s
                ORDER BY verse, token_index
                """,
                (primary_root, b_meta.number, ch, v_start, v_end),
            )
            tokens: Dict[int, List[Dict[str, Any]]] = {}
            for t in cur.fetchall():
                tokens.setdefault(t["verse"], []).append(t)

            cur.execute(
                """
                SELECT version_code, verse, text
                FROM reference_verses
                WHERE book_number = %s AND chapter = %s AND verse BETWEEN %s AND %s
                ORDER BY version_code, verse
                """,
                (b_meta.number, ch, v_start, v_end),
            )
            references: Dict[str, Dict[int, str]] = {}
            for r in cur.fetchall():
                references.setdefault(r["version_code"], {})[r["verse"]] = r["text"]

            cur.execute(
                """
                SELECT flavor_slug, model_id, verse, translated_text,
                       creed_score, creed_confidence, on_topic_prob, run_id
                FROM v_latest_translations
                WHERE book_number = %s AND chapter = %s
                  AND verse BETWEEN %s AND %s
                  AND target_language_code = 'en'
                  AND model_id = ANY(%s)
                ORDER BY flavor_slug, model_id, verse
                """,
                (b_meta.number, ch, v_start, v_end, ALL_ARENA_MODELS),
            )
            matrix: Dict[str, Dict[str, Dict[str, Any]]] = {}
            run_ids: set[int] = set()
            for r in cur.fetchall():
                cell = matrix.setdefault(r["flavor_slug"], {}).setdefault(
                    r["model_id"], {"verses": {}, "verse_scores": {}, "run_id": r["run_id"], "run_meta": None}
                )
                cell["verses"][r["verse"]] = r["translated_text"]
                if r["creed_score"] is not None:
                    cell["verse_scores"][r["verse"]] = float(r["creed_score"])
                run_ids.add(r["run_id"])

            if run_ids:
                cur.execute(
                    """
                    SELECT id, input_tokens, thought_tokens, output_tokens,
                           standard_cost_usd, batch_cost_usd, decision_cost_usd,
                           avg_creed_score, latency_ms, thinking_level, interaction_id
                    FROM translation_runs
                    WHERE id = ANY(%s)
                    """,
                    (list(run_ids),),
                )
                runs_by_id = {r["id"]: dict(r) for r in cur.fetchall()}
                for fl_cells in matrix.values():
                    for cell in fl_cells.values():
                        rm = runs_by_id.get(cell["run_id"])
                        if rm:
                            cell["run_meta"] = {
                                "input_tokens": rm["input_tokens"],
                                "thought_tokens": rm["thought_tokens"],
                                "output_tokens": rm["output_tokens"],
                                "cost_usd": float(rm["standard_cost_usd"] + rm["decision_cost_usd"]),
                                "batch_cost_usd": float(rm["batch_cost_usd"] + rm["decision_cost_usd"]),
                                "avg_creed_score": float(rm["avg_creed_score"]) if rm["avg_creed_score"] is not None else None,
                                "latency_ms": rm["latency_ms"],
                                "thinking_level": rm["thinking_level"],
                                "is_seed": rm["interaction_id"] == "antigravity-local-seed",
                            }

    esv_live: Dict[str, Any] = {"configured": is_esv_configured(), "verses": {}, "error": None}
    if include_esv and is_esv_configured():
        try:
            esv_live["verses"] = fetch_esv_chapter_live(
                b_meta, ch, bk_row["chapter_count"], v_end, bk_row["verse_count"], min_verse=v_start
            )
        except Exception as exc:  # noqa: BLE001
            esv_live["error"] = str(exc)

    return {
        "passage": {
            **dict(passage),
            "book_code": b_meta.code,
            "book_name": b_meta.name,
            "testament": b_meta.testament,
            "primary_root_edition": primary_root,
        },
        "verses": list(range(v_start, v_end + 1)),
        "sources": sources,
        "tokens": tokens,
        "references": references,
        "esv_live": esv_live,
        "matrix": matrix,
    }


@app.post("/api/arena/run")
def api_run_arena_passage(req: ArenaRunRequest) -> Dict[str, Any]:
    _load_dotenv_nonempty()
    if not (os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY")):
        raise HTTPException(status_code=400, detail="GEMINI_API_KEY is not configured in .env.")

    runs = run_arena_passage_matrix(
        passage_slug=req.passage_slug,
        models=req.models,
        flavors=req.flavors,
        thinking_level=req.thinking_level,
        evaluate_decisions=req.evaluate_decisions,
        force=req.force,
    )
    return {"executed": len(runs), "runs": runs}


@app.post("/api/arena/passages")
def api_add_custom_passage(req: CustomPassageRequest) -> Dict[str, Any]:
    try:
        b_meta = resolve_book(req.book)
    except KeyError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    if req.verse_end < req.verse_start:
        raise HTTPException(status_code=400, detail="verse_end must be >= verse_start")
    slug = f"{b_meta.code.lower()}-{req.chapter}-{req.verse_start}-{req.verse_end}"
    label = (
        f"{b_meta.name} {req.chapter}:{req.verse_start}"
        if req.verse_start == req.verse_end
        else f"{b_meta.name} {req.chapter}:{req.verse_start}–{req.verse_end}"
    )
    primary_root = "SRGNT" if b_meta.testament == "NT" else "WLC"
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT chapter_count FROM books WHERE book_number = %s", (b_meta.number,))
            bk_row = cur.fetchone()
            if not bk_row or req.chapter > bk_row["chapter_count"]:
                raise HTTPException(
                    status_code=400,
                    detail=f"{b_meta.name} has {bk_row['chapter_count'] if bk_row else 0} chapter(s), not chapter {req.chapter}.",
                )
            cur.execute(
                """
                SELECT MIN(verse) AS min_v, MAX(verse) AS max_v, COUNT(*) AS cnt
                FROM source_verses
                WHERE edition_code = %s AND book_number = %s AND chapter = %s
                """,
                (primary_root, b_meta.number, req.chapter),
            )
            sv_bounds = cur.fetchone()
            if (
                not sv_bounds
                or sv_bounds["cnt"] == 0
                or req.verse_start < sv_bounds["min_v"]
                or req.verse_end > sv_bounds["max_v"]
            ):
                raise HTTPException(
                    status_code=400,
                    detail=f"Verse range {req.verse_start}-{req.verse_end} is out of bounds for {b_meta.name} {req.chapter}.",
                )

            cur.execute("SELECT COALESCE(MAX(sort_order), 0) + 1 AS nxt FROM benchmark_passages")
            nxt = cur.fetchone()["nxt"]
            cur.execute(
                """
                INSERT INTO benchmark_passages (slug, label, subtitle, book_number, chapter, verse_start, verse_end, sort_order)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
                ON CONFLICT (slug) DO UPDATE SET subtitle = EXCLUDED.subtitle
                """,
                (slug, label, req.subtitle, b_meta.number, req.chapter, req.verse_start, req.verse_end, nxt),
            )
        conn.commit()
    return {"slug": slug, "label": label}


@app.post("/api/arena/vote")
def api_cast_arena_vote(req: ArenaVoteRequest) -> Dict[str, Any]:
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT 1 FROM benchmark_passages WHERE slug = %s", (req.passage_slug,))
            if not cur.fetchone():
                raise HTTPException(status_code=404, detail=f"Unknown benchmark passage: {req.passage_slug}")
            cur.execute("SELECT 1 FROM flavors WHERE slug = %s", (req.flavor_slug,))
            if not cur.fetchone():
                raise HTTPException(status_code=404, detail=f"Unknown flavor: {req.flavor_slug}")
            cur.execute("SELECT 1 FROM cost_rates WHERE model_id = %s", (req.winner_model_id,))
            if not cur.fetchone():
                raise HTTPException(status_code=404, detail=f"Unknown model: {req.winner_model_id}")

            cur.execute(
                """
                INSERT INTO arena_votes (passage_slug, flavor_slug, winner_model_id, created_at)
                VALUES (%s, %s, %s, NOW())
                ON CONFLICT (passage_slug, flavor_slug) DO UPDATE SET
                    winner_model_id = EXCLUDED.winner_model_id,
                    created_at = NOW()
                """,
                (req.passage_slug, req.flavor_slug, req.winner_model_id),
            )
        conn.commit()
    return {"ok": True}


@app.get("/api/audits")
def get_audits_and_versification() -> Dict[str, Any]:
    """Return book_audits ledger across books/flavors plus the 66-book versification catalog."""
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT ba.book_number, b.code AS book_code, b.name AS book_name, b.testament,
                       ba.flavor_slug, fl.short_code, ba.model_id, ba.audit_status,
                       ba.verses_expected, ba.verses_translated, ba.automated_issues,
                       ba.agent_notes, ba.axioms_adjusted, ba.audited_at
                FROM book_audits ba
                JOIN books b ON b.book_number = ba.book_number
                JOIN flavors fl ON fl.slug = ba.flavor_slug
                ORDER BY ba.book_number, fl.sort_order
                """
            )
            audits = cur.fetchall()

            cur.execute(
                """
                SELECT alignment_type, edition_code, COUNT(*) AS count,
                       SUM(CASE WHEN applied_to_source THEN 1 ELSE 0 END) AS applied_count
                FROM versification_alignments
                GROUP BY alignment_type, edition_code
                ORDER BY alignment_type
                """
            )
            versification_summary = cur.fetchall()

            cur.execute(
                """
                SELECT va.alignment_type, va.edition_code, b.code AS book_code,
                       va.source_ref, va.english_ref, va.applied_to_source, va.notes
                FROM versification_alignments va
                JOIN books b ON b.book_number = va.book_number
                WHERE va.testament = 'NT'
                ORDER BY va.alignment_type, va.book_number, va.id
                """
            )
            nt_alignments = cur.fetchall()

    return {
        "audits": audits,
        "versification_summary": versification_summary,
        "nt_alignments": nt_alignments,
    }
