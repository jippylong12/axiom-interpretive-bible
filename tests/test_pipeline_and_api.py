"""End-to-end verification tests for OpenBible database, blind root packets, cost math, and API."""

from __future__ import annotations
from decimal import Decimal
import unittest

from fastapi.testclient import TestClient

from openbible.canon import resolve_book
from openbible.db import get_conn
from openbible.esv_live import build_esv_passage_query, parse_esv_numbered_passage
from openbible.pipeline import compute_run_costs, fetch_blind_chapter_packet
from openbible.server import app


class OpenBibleVerificationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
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

    def test_blind_root_packet_strips_english_citations(self) -> None:
        # Use John 3 to verify 'John 3:16' never appears in the blind prompt packet
        jhn = resolve_book("JHN")
        verses, packet = fetch_blind_chapter_packet(jhn, 3, "SRGNT")
        self.assertEqual(len(verses), 36)
        self.assertNotIn("John", packet)
        self.assertNotIn("JHN", packet)
        self.assertNotIn("3:16", packet)
        self.assertIn("[V16]", packet)
        self.assertIn("ROOT: Οὕτως γὰρ ἠγάπησεν", packet)
        self.assertIn("lem=ἀγαπάω", packet)

    def test_gemini_cost_rate_math(self) -> None:
        # 1M uncached input + 1M output (incl. thought) on Helium ($1.50 + $7.50 = $9.00 std, $4.50 batch)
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

    def test_reader_and_export_endpoints(self) -> None:
        meta = self.client.get("/api/meta").json()
        self.assertEqual(len(meta["books"]), 66)
        self.assertEqual(len(meta["flavors"]), 6)

        ch = self.client.get("/api/chapter?book=PHM&chapter=1").json()
        self.assertEqual(len(ch["verses"]), 25)
        self.assertEqual(len(ch["flavors"]), 6)
        # Verify distinctness across flavors on v.2 (SRGNT 'sister' vs Byzantine 'beloved' vs Hebraic 'assembly')
        self.assertIn("sister", ch["flavors"]["anchor-literal"]["2"]["text"])
        self.assertIn("beloved Apphia", ch["flavors"]["patristic-byzantine"]["2"]["text"])
        self.assertIn("assembly", ch["flavors"]["messianic-hebraic"]["2"]["text"])

        usfm = self.client.get("/api/export/messianic-hebraic?fmt=usfm&book=PHM")
        self.assertEqual(usfm.status_code, 200)
        self.assertIn("\\id PHM AIBH", usfm.text)
        self.assertIn("\\v 1 ", usfm.text)

        costs = self.client.get("/api/costs").json()
        self.assertGreaterEqual(len(costs["projections"]), 4)

    def test_esv_live_query_and_parser_quarantine(self) -> None:
        phm = resolve_book("PHM")
        php = resolve_book("PHP")
        self.assertEqual(build_esv_passage_query(phm, 1, 1, 25), "Philemon 1-25")
        self.assertEqual(build_esv_passage_query(php, 2, 4, 30), "Philippians 2:1-30")

        sample = " [1] Paul, a prisoner for Christ Jesus, and Timothy our brother,\n\n[2] and Apphia our sister (ESV)"
        parsed = parse_esv_numbered_passage(sample)
        self.assertEqual(parsed[1], "Paul, a prisoner for Christ Jesus, and Timothy our brother,")
        self.assertEqual(parsed[2], "and Apphia our sister")


if __name__ == "__main__":
    unittest.main()
