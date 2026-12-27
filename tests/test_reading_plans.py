from __future__ import annotations

import unittest

from openbible.reading_plans import (
    ALLOWED_PLAN_DURATIONS,
    BOOK_CHAPTER_COUNTS,
    FORBIDDEN_EXTERNAL_BIBLE_RE,
    PLAN_CATEGORIES,
    generate_reading_plans_catalog,
)


class ReadingPlansCatalogTests(unittest.TestCase):
    def test_generates_sixty_valid_whole_day_plans_with_zero_external_bible_names(self) -> None:
        plans = generate_reading_plans_catalog()
        self.assertEqual(len(plans), 60)

        # Featured starter plans are pinned at sort_order 0..3
        self.assertEqual(
            [p["id"] for p in plans[:4]],
            ["gospels-30", "nt-90", "wisdom-prophecy-14", "letters-grace-7"],
        )

        valid_categories = {c["id"] for c in PLAN_CATEGORIES}
        total_day_rows = 0
        for idx, plan in enumerate(plans):
            self.assertEqual(plan["sort_order"], idx)
            self.assertIn(plan["category"], valid_categories)
            self.assertIn(plan["total_days"], ALLOWED_PLAN_DURATIONS)
            self.assertEqual(len(plan["days"]), plan["total_days"])
            total_day_rows += len(plan["days"])

            for field in (
                plan["id"],
                plan["title"],
                plan["subtitle"],
                plan["category_label"],
                plan["tags"],
                plan["daily_pace_label"],
            ):
                self.assertIsNone(FORBIDDEN_EXTERNAL_BIBLE_RE.search(field))

            for day in plan["days"]:
                self.assertTrue(day["chapters"])
                self.assertTrue(day["ranges"])
                seen_same_day = set()
                for ch in day["chapters"]:
                    code = ch["book_code"]
                    cnum = ch["chapter"]
                    self.assertIn(code, BOOK_CHAPTER_COUNTS)
                    self.assertGreaterEqual(cnum, 1)
                    self.assertLessEqual(cnum, BOOK_CHAPTER_COUNTS[code])
                    self.assertNotIn((code, cnum), seen_same_day)
                    seen_same_day.add((code, cnum))

        self.assertEqual(total_day_rows, 3191)

        # Verify Chronological 365 covers every single one of the 1,189 canonical chapters
        chrono = next(p for p in plans if p["id"] == "bible-chronological-365")
        chrono_pairs = [
            (ch["book_code"], ch["chapter"])
            for day in chrono["days"]
            for ch in day["chapters"]
        ]
        self.assertEqual(len(chrono_pairs), 1189)
        self.assertEqual(len(set(chrono_pairs)), 1189)


if __name__ == "__main__":
    unittest.main()
