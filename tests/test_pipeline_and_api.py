"""End-to-end and regression verification tests for OpenBible database, pipeline, CLI, and API."""

from __future__ import annotations
import argparse
from contextlib import contextmanager
from decimal import Decimal
import os
from pathlib import Path
import stat
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import MagicMock, patch

from fastapi.testclient import TestClient
import psycopg
from psycopg.rows import dict_row

from openbible.audit import audit_translated_book
from openbible.canon import resolve_book
from openbible.cli import cmd_arena, cmd_export
from openbible.creeds import seed_flavors_to_db
from openbible.db import get_conn, get_database_url
from openbible.esv_live import build_esv_passage_query, parse_esv_numbered_passage
from openbible.ingest import apply_schema_migrations, import_private_reference
from openbible.pipeline import (
    ALL_ARENA_MODELS,
    apply_tradition_brackets,
    compute_run_costs,
    fetch_blind_chapter_packet,
    translate_book,
    translate_chapter,
)
from openbible.seed_samples import seed_philemon_samples
from openbible.server import _load_dotenv_nonempty, _upsert_dotenv_key, app
from openbible.site_builder import build_public_site_data
from openbible.versification import _strip_anchored_phrase, apply_and_catalog_versification


class OpenBibleVerificationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        seed_flavors_to_db()
        seed_philemon_samples()
        cls.client = TestClient(app)

    def test_database_corpora_completeness(self) -> None:
        with get_conn() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT COUNT(*) AS n FROM books")
                self.assertEqual(cur.fetchone()["n"], 66)

                cur.execute("SELECT edition_code, COUNT(*) AS n FROM source_verses GROUP BY 1")
                ed_counts = {r["edition_code"]: r["n"] for r in cur.fetchall()}
                self.assertGreater(ed_counts["WLC"], 23000)
                self.assertGreater(ed_counts["SRGNT"], 7900)
                self.assertGreater(ed_counts["BYZ_RP"], 7900)

                cur.execute("SELECT version_code, COUNT(*) AS n FROM reference_verses GROUP BY 1")
                ref_counts = {r["version_code"]: r["n"] for r in cur.fetchall()}
                for code in ("BSB", "WEB", "KJV", "YLT"):
                    self.assertGreater(ref_counts[code], 31000, f"{code} missing verses")

    def test_blind_root_packet_strips_english_citations_and_separates_byz_tokens(self) -> None:
        jhn = resolve_book("JHN")
        verses, packet = fetch_blind_chapter_packet(jhn, 3, "SRGNT")
        self.assertEqual(len(verses), 36)
        self.assertNotIn("John", packet)
        self.assertNotIn("JHN", packet)
        self.assertNotIn("3:16", packet)
        self.assertIn("[V16]", packet)
        self.assertIn("ROOT: Οὕτως γὰρ ἠγάπησεν", packet)
        self.assertIn("lem=ἀγαπάω", packet)

        # Regression: BYZ_RP must never cross-attach Alexandrian SRGNT token parses
        byz_verses, byz_packet = fetch_blind_chapter_packet(jhn, 1, "BYZ_RP", verse_start=1, verse_end=5)
        self.assertEqual(len(byz_verses), 5)
        self.assertNotIn("PARSE:", byz_packet)
        self.assertIn("Byzantine Majority Greek stream", byz_packet)

    def test_gemini_cost_rate_math_and_missing_total_tokens_fallback(self) -> None:
        std, batch = compute_run_costs(
            model_id="gemini-helium",
            input_tokens=1_000_000,
            cached_tokens=0,
            thought_tokens=200_000,
            output_tokens=800_000,
            total_tokens=2_000_000,
        )
        self.assertEqual(std, Decimal("9.000000"))
        self.assertEqual(batch, Decimal("4.500000"))

        # Regression: when usage.total_tokens is None/0, translate_chapter must include thought_tokens in tot_toks
        fake_interaction = SimpleNamespace(
            id="test-interaction-thought-fallback",
            output_text='{"verses":[{"v":1,"text":"Paul, a prisoner of Christ Jesus."}]}',
            usage=SimpleNamespace(
                total_input_tokens=100_000,
                total_cached_tokens=0,
                total_thought_tokens=150_000,
                total_output_tokens=50_000,
                total_tokens=None,
            ),
        )
        fake_client = MagicMock()
        fake_client.interactions.create.return_value = fake_interaction

        schema_name = f"_test_tok_fallback_{os.getpid()}"
        with psycopg.connect(get_database_url(), row_factory=dict_row) as admin_conn:
            with admin_conn.cursor() as cur:
                cur.execute(f"DROP SCHEMA IF EXISTS {schema_name} CASCADE")
                cur.execute(f"CREATE SCHEMA {schema_name}")
            admin_conn.commit()
        try:
            @contextmanager
            def isolated_conn():
                conn = psycopg.connect(
                    get_database_url(),
                    row_factory=dict_row,
                    options=f"-c search_path={schema_name}",
                )
                try:
                    yield conn
                finally:
                    conn.close()

            with isolated_conn() as sconn:
                apply_schema_migrations(sconn)
                with sconn.cursor() as cur:
                    cur.execute(
                        "INSERT INTO books (book_number, code, osis_code, name, testament, chapter_count, verse_count) VALUES (57, 'PHM', 'Phlm', 'Philemon', 'NT', 1, 1)"
                    )
                    cur.execute(
                        "INSERT INTO source_editions (code, name, language, testament, license, source_url, citation) VALUES ('SRGNT', 'SRGNT', 'grc', 'NT', 'CC BY 4.0', 'https://example.org', 'SRGNT'), ('WLC', 'WLC', 'heb', 'OT', 'PD', 'https://example.org', 'WLC')"
                    )
                    cur.execute(
                        "INSERT INTO source_verses (edition_code, book_number, chapter, verse, raw_text) VALUES ('SRGNT', 57, 1, 1, 'Παῦλος δέσμιος Χριστοῦ Ἰησοῦ')"
                    )
                    cur.execute(
                        """
                        INSERT INTO flavors (slug, short_code, display_name, tradition_family, source_edition_nt, source_edition_ot, target_reading_grade, tagline, creed_summary, authored_by_model)
                        VALUES ('clear-modern', 'AIBM', 'Axiom Modern', 'Modern', 'SRGNT', 'WLC', 'Grade 8', 'Modern', 'Clear modern English.', 'gemini-4-carbon')
                        """
                    )
                sconn.commit()

            with (
                patch("openbible.pipeline.get_conn", isolated_conn),
                patch.dict(os.environ, {"GEMINI_API_KEY": "dummy_test_key"}, clear=False),
                patch("google.genai.Client", return_value=fake_client),
            ):
                res = translate_chapter(
                    "PHM",
                    1,
                    "clear-modern",
                    model_id="gemini-4-carbon",
                    evaluate_decisions=False,
                )
                # Carbon: 100k in * $4/1M = $0.40; (50k out + 150k thought) * $20/1M = $4.00 => $4.40 standard
                self.assertAlmostEqual(res["standard_cost_usd"], 4.40, places=5)
        finally:
            with psycopg.connect(get_database_url()) as cleanup_conn:
                with cleanup_conn.cursor() as cur:
                    cur.execute(f"DROP SCHEMA IF EXISTS {schema_name} CASCADE")
                cleanup_conn.commit()

    def test_fresh_schema_migrations_and_anchored_versification(self) -> None:
        # Regression: sql/001..004 must apply cleanly on a brand-new empty DB before `books` rows exist,
        # and versification must anchor phrase splits and record truthful applied_to_source flags.
        self.assertEqual(_strip_anchored_phrase("foo bar baz", "baz", "tail"), "foo bar")
        self.assertIsNone(_strip_anchored_phrase("foo baz bar", "baz", "tail"))
        self.assertEqual(_strip_anchored_phrase("foo bar baz", "foo", "head"), "bar baz")
        self.assertIsNone(_strip_anchored_phrase("bar foo baz", "foo", "head"))

        schema_name = f"_test_fresh_mig_{os.getpid()}"
        with psycopg.connect(get_database_url(), row_factory=dict_row) as admin_conn:
            with admin_conn.cursor() as cur:
                cur.execute(f"DROP SCHEMA IF EXISTS {schema_name} CASCADE")
                cur.execute(f"CREATE SCHEMA {schema_name}")
            admin_conn.commit()
        try:
            @contextmanager
            def isolated_conn():
                conn = psycopg.connect(
                    get_database_url(),
                    row_factory=dict_row,
                    options=f"-c search_path={schema_name}",
                )
                try:
                    yield conn
                finally:
                    conn.close()

            with isolated_conn() as sconn:
                applied_files = apply_schema_migrations(sconn)
                self.assertGreaterEqual(len(applied_files), 4)
                with sconn.cursor() as cur:
                    for b_code in ("ACT", "2CO", "3JN", "REV", "ROM", "GAL", "EPH", "PHP", "1TH", "1JN"):
                        bm = resolve_book(b_code)
                        cur.execute(
                            "INSERT INTO books (book_number, code, osis_code, name, testament, chapter_count, verse_count) VALUES (%s, %s, %s, %s, 'NT', 28, 100)",
                            (bm.number, bm.code, bm.osis, bm.name),
                        )
                    cur.execute(
                        "INSERT INTO source_editions (code, name, language, testament, license, source_url, citation) VALUES ('SRGNT', 'SRGNT', 'grc', 'NT', 'CC BY 4.0', 'https://example.org', 'SRGNT'), ('WLC', 'WLC', 'heb', 'OT', 'PD', 'https://example.org', 'WLC')"
                    )
                    # Insert Acts 19:40 with exact tail so it splits into 19:41, while leaving others empty
                    act_num = resolve_book("ACT").number
                    cur.execute(
                        """
                        INSERT INTO source_verses (edition_code, book_number, chapter, verse, raw_text)
                        VALUES ('SRGNT', %s, 19, 40, 'καὶ γὰρ κινδυνεύομεν ἐγκαλεῖσθαι. Καὶ ταῦτα εἰπὼν, ἀπέλυσεν τὴν ἐκκλησίαν.')
                        """,
                        (act_num,),
                    )
                sconn.commit()

            with (
                patch("openbible.versification.get_conn", isolated_conn),
                patch("openbible.versification.RAW_DIR", Path("/nonexistent_raw_dir_for_test")),
            ):
                summary = apply_and_catalog_versification()
                # Only ACT 19:41 matched; missing books/verses must NOT falsely claim applied_to_source=TRUE
                self.assertEqual(summary["nt_boundary_alignments_applied"], 1)

            with isolated_conn() as sconn:
                with sconn.cursor() as cur:
                    cur.execute("SELECT raw_text FROM source_verses WHERE book_number = %s AND chapter = 19 AND verse = 41", (act_num,))
                    self.assertEqual(cur.fetchone()["raw_text"], "Καὶ ταῦτα εἰπὼν, ἀπέλυσεν τὴν ἐκκλησίαν.")
                    cur.execute("SELECT source_ref, applied_to_source FROM versification_alignments")
                    flags = {r["source_ref"]: r["applied_to_source"] for r in cur.fetchall()}
                    self.assertTrue(flags["ACT 19:40b"])
                    self.assertFalse(flags["GAL 2:19"])
        finally:
            with psycopg.connect(get_database_url()) as cleanup_conn:
                with cleanup_conn.cursor() as cur:
                    cur.execute(f"DROP SCHEMA IF EXISTS {schema_name} CASCADE")
                cleanup_conn.commit()

    def test_translate_book_checks_byzantine_edition_verse_counts(self) -> None:
        # Mark 9 has 50 verses in BYZ_RP vs 48 in SRGNT (vv. 44, 46 omitted in SRGNT).
        # If AIBP only had 48 verses covered on a mock model, translate_book must NOT skip Mark 9!
        with patch("openbible.pipeline.translate_chapter") as mock_tr:
            mock_tr.return_value = {"chapter": 9, "flavor": "patristic-byzantine"}
            schema_name = f"_test_byz_book_{os.getpid()}"
            with psycopg.connect(get_database_url(), row_factory=dict_row) as admin_conn:
                with admin_conn.cursor() as cur:
                    cur.execute(f"DROP SCHEMA IF EXISTS {schema_name} CASCADE")
                    cur.execute(f"CREATE SCHEMA {schema_name}")
                admin_conn.commit()
            try:
                @contextmanager
                def isolated_conn():
                    conn = psycopg.connect(
                        get_database_url(),
                        row_factory=dict_row,
                        options=f"-c search_path={schema_name}",
                    )
                    try:
                        yield conn
                    finally:
                        conn.close()

                with isolated_conn() as sconn:
                    apply_schema_migrations(sconn)
                    with sconn.cursor() as cur:
                        cur.execute(
                            "INSERT INTO books (book_number, code, osis_code, name, testament, chapter_count, verse_count) VALUES (41, 'MRK', 'Mark', 'Mark', 'NT', 1, 50)"
                        )
                        cur.execute(
                            "INSERT INTO source_editions (code, name, language, testament, license, source_url, citation) VALUES ('SRGNT', 'SRGNT', 'grc', 'NT', 'CC BY', 'https://example.org', 'SRGNT'), ('BYZ_RP', 'BYZ', 'grc', 'NT', 'PD', 'https://example.org', 'BYZ'), ('WLC', 'WLC', 'heb', 'OT', 'PD', 'https://example.org', 'WLC')"
                        )
                        for v in range(1, 49):
                            cur.execute("INSERT INTO source_verses (edition_code, book_number, chapter, verse, raw_text) VALUES ('SRGNT', 41, 1, %s, 'g')", (v,))
                        for v in range(1, 51):
                            cur.execute("INSERT INTO source_verses (edition_code, book_number, chapter, verse, raw_text) VALUES ('BYZ_RP', 41, 1, %s, 'g')", (v,))
                        cur.execute(
                            """
                            INSERT INTO flavors (slug, short_code, display_name, tradition_family, source_edition_nt, source_edition_ot, target_reading_grade, tagline, creed_summary, authored_by_model)
                            VALUES ('patristic-byzantine', 'AIBP', 'Byzantine', 'Byz', 'BYZ_RP', 'WLC', 'G10', 'Byz', 'Byz', 'gemini-4-carbon')
                            """
                        )
                        cur.execute(
                            """
                            INSERT INTO translation_runs (flavor_slug, model_id, source_edition_code, book_number, chapter, verse_count, status)
                            VALUES ('patristic-byzantine', 'gemini-4-carbon', 'BYZ_RP', 41, 1, 48, 'completed') RETURNING id
                            """
                        )
                        rid = cur.fetchone()["id"]
                        for v in range(1, 49):
                            cur.execute(
                                "INSERT INTO translated_verses (run_id, flavor_slug, target_language_code, model_id, book_number, chapter, verse, translated_text) VALUES (%s, 'patristic-byzantine', 'en', 'gemini-4-carbon', 41, 1, %s, 't')",
                                (rid, v),
                            )
                    sconn.commit()

                with patch("openbible.pipeline.get_conn", isolated_conn):
                    translate_book("MRK", flavors=["patristic-byzantine"], max_workers=1)
                    self.assertEqual(mock_tr.call_count, 1)
            finally:
                with psycopg.connect(get_database_url()) as cleanup_conn:
                    with cleanup_conn.cursor() as cur:
                        cur.execute(f"DROP SCHEMA IF EXISTS {schema_name} CASCADE")
                    cleanup_conn.commit()

    def test_dotenv_security_and_nonempty_shell_preservation(self) -> None:
        # 1. POST /api/keys must reject newline/control injection and internal whitespace
        bad_nl = self.client.post("/api/keys", json={"gemini_api_key": "valid_prefix\nDATABASE_URL=postgresql://evil"})
        self.assertEqual(bad_nl.status_code, 400)
        bad_ws = self.client.post("/api/keys", json={"esv_api_key": "tok1 tok2"})
        self.assertEqual(bad_ws.status_code, 400)

        # 2. _upsert_dotenv_key enforces 0o600 permissions and rejects newlines
        with tempfile.TemporaryDirectory() as tmpdir:
            env_file = Path(tmpdir) / ".env"
            _upsert_dotenv_key(env_file, "GEMINI_API_KEY", "test_secret_123")
            self.assertEqual(stat.S_IMODE(env_file.stat().st_mode), 0o600)
            with self.assertRaises(ValueError):
                _upsert_dotenv_key(env_file, "GEMINI_API_KEY", "a\nb")

            # 3. _load_dotenv_nonempty must not wipe out existing shell env vars with blank .env placeholders
            env_file.write_text("TEST_SHELL_PRESERVE=\nTEST_DOTENV_FILL=from_dotenv\n", encoding="utf-8")
            with patch.dict(os.environ, {"TEST_SHELL_PRESERVE": "keep_me"}, clear=False):
                os.environ.pop("TEST_DOTENV_FILL", None)
                _load_dotenv_nonempty(env_file)
                self.assertEqual(os.environ["TEST_SHELL_PRESERVE"], "keep_me")
                self.assertEqual(os.environ["TEST_DOTENV_FILL"], "from_dotenv")
                os.environ.pop("TEST_DOTENV_FILL", None)

    def test_reader_export_and_cost_endpoints(self) -> None:
        meta = self.client.get("/api/meta").json()
        self.assertEqual(len(meta["books"]), 66)
        self.assertEqual(len(meta["flavors"]), 6)

        ch = self.client.get("/api/chapter?book=PHM&chapter=1").json()
        self.assertEqual(len(ch["verses"]), 25)
        self.assertEqual(len(ch["flavors"]), 6)
        self.assertIn("sister", ch["flavors"]["anchor-literal"]["2"]["text"])
        self.assertIn("beloved Apphia", ch["flavors"]["patristic-byzantine"]["2"]["text"])
        self.assertIn("assembly", ch["flavors"]["messianic-hebraic"]["2"]["text"])

        usfm = self.client.get("/api/export/messianic-hebraic?fmt=usfm&book=PHM")
        self.assertEqual(usfm.status_code, 200)
        self.assertIn("\\id PHM AIBH", usfm.text)
        self.assertIn('filename="AIBH_en_PHM.usfm"', usfm.headers["content-disposition"])

        # Regression: invalid lang header injection => 422; unknown flavor or book => 404 (not 500); model filter respected
        inj = self.client.get('/api/export/clear-modern?lang=en"%0d%0aX-Evil:1')
        self.assertEqual(inj.status_code, 422)
        self.assertEqual(self.client.get("/api/export/no-such-flavor").status_code, 404)
        self.assertEqual(self.client.get("/api/export/clear-modern?book=NO_SUCH_BOOK").status_code, 404)

        jhn_carbon = self.client.get("/api/export/clear-modern?fmt=json&book=JHN&model=gemini-4-carbon")
        self.assertEqual(jhn_carbon.status_code, 200)
        for v_row in jhn_carbon.json()["verses"]:
            self.assertEqual(v_row["model_id"], "gemini-4-carbon")

        # Regression: /api/costs excludes 6 antigravity-local-seed runs from paid_api_runs and reflects flex billed spend
        costs = self.client.get("/api/costs").json()
        self.assertGreaterEqual(len(costs["projections"]), 4)
        totals = costs["totals"]
        self.assertEqual(totals["total_runs"] - totals["paid_api_runs"], 6)
        self.assertIn("total_billed_usd", totals)
        self.assertLessEqual(float(totals["total_billed_usd"]), float(totals["total_standard_usd"]))
        for r in costs["recent_runs"]:
            expected_billed = (
                float(r["batch_cost_usd"]) if r["service_tier"] in ("flex", "batch") else float(r["standard_cost_usd"])
            ) + float(r["decision_cost_usd"])
            self.assertAlmostEqual(float(r["billed_cost_usd"]), expected_billed, places=5)

    def test_arena_endpoints_validate_bounds_and_foreign_keys(self) -> None:
        self.assertEqual(
            self.client.post("/api/arena/passages", json={"book": "FAKEBOOK", "chapter": 1, "verse_start": 1, "verse_end": 3}).status_code,
            404,
        )
        self.assertEqual(
            self.client.post("/api/arena/passages", json={"book": "PHM", "chapter": 9, "verse_start": 1, "verse_end": 3}).status_code,
            400,
        )
        self.assertEqual(
            self.client.post("/api/arena/passages", json={"book": "PHM", "chapter": 1, "verse_start": 1, "verse_end": 99}).status_code,
            400,
        )
        self.assertEqual(
            self.client.post("/api/arena/vote", json={"passage_slug": "missing-slug", "flavor_slug": "clear-modern", "winner_model_id": "gemini-4-carbon"}).status_code,
            404,
        )
        self.assertEqual(
            self.client.post("/api/arena/vote", json={"passage_slug": "jhn-1-1-5", "flavor_slug": "missing-flavor", "winner_model_id": "gemini-4-carbon"}).status_code,
            404,
        )
        self.assertEqual(
            self.client.post("/api/arena/vote", json={"passage_slug": "jhn-1-1-5", "flavor_slug": "clear-modern", "winner_model_id": "missing-model"}).status_code,
            404,
        )

    def test_cli_arena_all_models_and_export_model_filter(self) -> None:
        with patch("openbible.cli.run_arena_passage_matrix", return_value=[]) as mock_arena:
            args = argparse.Namespace(
                passages="jhn-1-1-5",
                models="all",
                flavors="all",
                thinking="medium",
                evaluate=True,
                force=False,
                workers=2,
            )
            cmd_arena(args)
            self.assertEqual(mock_arena.call_args.kwargs["models"], ALL_ARENA_MODELS)

        with tempfile.TemporaryDirectory() as tmpdir:
            out_file = Path(tmpdir) / "export.json"
            ex_args = argparse.Namespace(
                flavor="clear-modern",
                format="json",
                lang="en",
                book="JHN",
                model="gemini-4-carbon",
                out=str(out_file),
            )
            cmd_export(ex_args)
            self.assertTrue(out_file.exists())
            self.assertNotIn("gemini-3.5-flash-lite", out_file.read_text(encoding="utf-8"))

    def test_import_private_reference_tsv_with_header(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            tsv_path = Path(tmpdir) / "sample.tsv"
            tsv_path.write_text(
                "Book\tChapter\tVerse\tText\nPhilemon\t1\t1\tPrivate comparison sample verse.\n",
                encoding="utf-8",
            )
            try:
                imported = import_private_reference("TMP_TSV_TEST", "Temp TSV Test", tsv_path)
                self.assertEqual(imported, 1)
            finally:
                with get_conn() as conn:
                    with conn.cursor() as cur:
                        cur.execute("DELETE FROM reference_verses WHERE version_code = 'TMP_TSV_TEST'")
                        cur.execute("DELETE FROM reference_versions WHERE code = 'TMP_TSV_TEST'")
                    conn.commit()

    def test_philemon_audit_clean_and_status_not_downgraded(self) -> None:
        phm_report = audit_translated_book("PHM", model_id="gemini-4-carbon", persist=True, mark_status="human_approved")
        self.assertEqual(phm_report["issue_count"], 0)

        # Re-running with mark_status=None must NOT downgrade human_approved back to auto_checked
        audit_translated_book("PHM", model_id="gemini-4-carbon", persist=True, mark_status=None)
        with get_conn() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "SELECT DISTINCT audit_status FROM book_audits WHERE book_number = %s AND model_id = 'gemini-4-carbon'",
                    (resolve_book("PHM").number,),
                )
                statuses = {r["audit_status"] for r in cur.fetchall()}
                self.assertEqual(statuses, {"human_approved"})

    def test_static_ui_regressions(self) -> None:
        reader_html = self.client.get("/").text
        self.assertIn('id="run-lang-code"', reader_html)
        self.assertIn('spanish: "es", swahili: "sw"', reader_html)
        self.assertIn('id="export-model-select"', reader_html)
        self.assertIn("fl.source_edition_ot", reader_html)
        self.assertIn("r.billed_cost_usd", reader_html)
        self.assertIn("t.total_billed_usd", reader_html)

        arena_html = self.client.get("/arena").text
        self.assertIn("Compare ${shownModels.length} Models", arena_html)

    def test_gospel_pericope_overlays_and_tradition_brackets(self) -> None:
        mrk_verses, mrk_pkt = fetch_blind_chapter_packet(resolve_book("MRK"), 16, "SRGNT")
        self.assertEqual(len(mrk_verses), 20)
        self.assertIn("[V9]", mrk_pkt)
        self.assertIn("[V20]", mrk_pkt)
        self.assertNotIn("Mark", mrk_pkt)

        jhn8_verses, jhn8_pkt = fetch_blind_chapter_packet(resolve_book("JHN"), 8, "SRGNT")
        self.assertEqual(len(jhn8_verses), 59)
        self.assertIn("[V1]", jhn8_pkt)
        self.assertIn("[V10]", jhn8_pkt)
        self.assertNotIn("John", jhn8_pkt)

        mat16_verses, _ = fetch_blind_chapter_packet(resolve_book("MAT"), 16, "SRGNT")
        self.assertEqual(len(mat16_verses), 28)
        v2_txt = next(r["raw_text"] for r in mat16_verses if r["verse"] == 2)
        self.assertIn("Εὐδία", v2_txt)

        luk23_verses, _ = fetch_blind_chapter_packet(resolve_book("LUK"), 23, "SRGNT", verse_start=33, verse_end=35)
        v34_txt = next(r["raw_text"] for r in luk23_verses if r["verse"] == 34)
        self.assertIn("Πάτερ", v34_txt)

        rev13_verses, _ = fetch_blind_chapter_packet(resolve_book("REV"), 13, "SRGNT", verse_start=6, verse_end=8)
        rev7_txt = next(r["raw_text"] for r in rev13_verses if r["verse"] == 7)
        self.assertIn("πόλεμον", rev7_txt)

        sample = {8: "They were afraid.", 9: "Now after he rose early...", 15: "Go into all the world.", 20: "...accompanying signs."}
        aibm = apply_tradition_brackets("MRK", 16, "clear-modern", sample)
        self.assertEqual(aibm[8], "They were afraid.")
        self.assertTrue(aibm[9].startswith("[[Now"))
        self.assertEqual(aibm[15], "Go into all the world.")
        self.assertTrue(aibm[20].endswith("signs.]]"))

        aibc = apply_tradition_brackets("MRK", 16, "catholic-literary", sample)
        self.assertFalse(aibc[9].startswith("[["))
        self.assertFalse(aibc[20].endswith("]]"))

    def test_public_site_builder_exports_cc0_bundle(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            pub = Path(tmpdir) / "public"
            summary = build_public_site_data(output_public_dir=pub)
            self.assertGreaterEqual(summary["aibm_verses"], 190)
            self.assertTrue((pub / "data" / "site-bundle.json").exists())
            self.assertTrue((pub / "downloads" / "AIBM_en.txt").exists())
            self.assertTrue((pub / "downloads" / "AIBM_en.usfm").exists())
            self.assertTrue((pub / "downloads" / "AIBM_en.json").exists())
            txt = (pub / "downloads" / "AIBM_en.txt").read_text(encoding="utf-8")
            self.assertIn("CC0 1.0 Universal", txt)
            self.assertNotIn("Crossway", txt)

    def test_wlc_ketiv_qere_and_ot_english_versification(self) -> None:
        from openbible.db import get_conn

        with get_conn() as conn:
            with conn.cursor() as cur:
                # 1 Kings 4 has 34 verses (1Kgs 5:1-14 shifted to 4:21-34), 1 Kings 5 has 18, 1 Kings 22 has 53
                for ch, expected_v in [(4, 34), (5, 18), (22, 53)]:
                    cur.execute(
                        "SELECT COUNT(*) AS n, MAX(verse) AS mv FROM source_verses WHERE edition_code='WLC' AND book_number=11 AND chapter=%s",
                        (ch,),
                    )
                    row = cur.fetchone()
                    self.assertEqual(row["n"], expected_v)
                    self.assertEqual(row["mv"], expected_v)

                # 1 Kings 1:27 & 5:3 resolve Masoretic Qere vocalized words and record Ketiv provenance
                cur.execute(
                    "SELECT surface, syntax_role FROM source_tokens WHERE edition_code='WLC' AND book_number=11 AND chapter=1 AND verse=27 AND syntax_role LIKE 'qere%%'"
                )
                q1 = cur.fetchone()
                self.assertIsNotNone(q1)
                self.assertIn("ketiv=", q1["syntax_role"])

                cur.execute(
                    "SELECT surface, syntax_role FROM source_tokens WHERE edition_code='WLC' AND book_number=11 AND chapter=5 AND verse=3 AND syntax_role LIKE 'qere%%'"
                )
                q2 = cur.fetchone()
                self.assertIsNotNone(q2)
                self.assertIn("ketiv=", q2["syntax_role"])

    def test_esv_live_query_and_parser_quarantine(self) -> None:
        phm = resolve_book("PHM")
        php = resolve_book("PHP")
        self.assertEqual(build_esv_passage_query(phm, 1, 1, 25), "Philemon 1-25")
        self.assertEqual(build_esv_passage_query(php, 2, 4, 30), "Philippians 2:1-30")

        sample = " [1] Paul, a prisoner for Christ Jesus, and Timothy our brother,\n\n[2] and Apphia our sister (ESV)"
        parsed = parse_esv_numbered_passage(sample)
        self.assertEqual(parsed[1], "Paul, a prisoner for Christ Jesus, and Timothy our brother,")
        self.assertEqual(parsed[2], "and Apphia our sister")

    def test_self_correction_glitch_regex_guardrail(self) -> None:
        from openbible.audit import SELF_CORRECTION_GLITCH

        self.assertIsNotNone(SELF_CORRECTION_GLITCH.search("weighed down with sleep, edit: when they woke"))
        self.assertIsNotNone(SELF_CORRECTION_GLITCH.search("cannot hate you, directory—no, wait: The world"))
        self.assertIsNotNone(SELF_CORRECTION_GLITCH.search("enter the Kingdom, buy only the person"))
        self.assertIsNotNone(SELF_CORRECTION_GLITCH.search("figures of speech, bit will tell you plainly"))
        self.assertIsNone(SELF_CORRECTION_GLITCH.search("Take nothing for the journey—no bread, no bag"))
        self.assertIsNone(SELF_CORRECTION_GLITCH.search("wait patiently for the LORD"))


if __name__ == "__main__":
    unittest.main()
