-- OpenBible Migration 002: Model Shootout Arena, Famous Passages, Votes, and Carbon Seed Reclassification

BEGIN;

ALTER TABLE translation_runs
    ADD COLUMN IF NOT EXISTS verse_start SMALLINT,
    ADD COLUMN IF NOT EXISTS verse_end SMALLINT;

-- Reclassify Philemon 1 Antigravity starter runs under gemini-4-carbon (preserving $0 spend & seed tag)
UPDATE translated_verses
SET model_id = 'gemini-4-carbon'
WHERE model_id = 'antigravity-carbon-seed';

UPDATE translation_runs
SET model_id = 'gemini-4-carbon',
    verse_start = 1,
    verse_end = verse_count
WHERE model_id = 'antigravity-carbon-seed';

CREATE TABLE IF NOT EXISTS benchmark_passages (
    slug VARCHAR(40) PRIMARY KEY,
    label TEXT NOT NULL,
    subtitle TEXT NOT NULL,
    book_number SMALLINT NOT NULL REFERENCES books(book_number),
    chapter SMALLINT NOT NULL,
    verse_start SMALLINT NOT NULL,
    verse_end SMALLINT NOT NULL,
    sort_order SMALLINT NOT NULL DEFAULT 1
);

INSERT INTO benchmark_passages (slug, label, subtitle, book_number, chapter, verse_start, verse_end, sort_order)
SELECT v.slug, v.label, v.subtitle, v.book_number, v.chapter, v.verse_start, v.verse_end, v.sort_order
FROM (
    VALUES
        ('jhn-1-1-5', 'John 1:1–5', 'Prologue · Logos, Creation & Light (Greek NT)', 43, 1, 1, 5, 1),
        ('jhn-3-16-21', 'John 3:16–21', 'Nicodemus · Ultimate Memorization-Resistance Test (Greek NT)', 43, 3, 16, 21, 2),
        ('php-2-5-11', 'Philippians 2:5–11', 'The Christ Hymn · Kenosis & Exaltation (Greek NT)', 50, 2, 5, 11, 3),
        ('rom-8-28-32', 'Romans 8:28–32', 'Golden Chain · Pauline Logic & Forensic Terms (Greek NT)', 45, 8, 28, 32, 4),
        ('psa-23-1-6', 'Psalm 23:1–6', 'The Shepherd Psalm · Hebrew Poetry & Chesed (Hebrew OT)', 19, 23, 1, 6, 5)
) AS v(slug, label, subtitle, book_number, chapter, verse_start, verse_end, sort_order)
WHERE EXISTS (SELECT 1 FROM books b WHERE b.book_number = v.book_number)
ON CONFLICT (slug) DO UPDATE SET
    label = EXCLUDED.label,
    subtitle = EXCLUDED.subtitle,
    book_number = EXCLUDED.book_number,
    chapter = EXCLUDED.chapter,
    verse_start = EXCLUDED.verse_start,
    verse_end = EXCLUDED.verse_end,
    sort_order = EXCLUDED.sort_order;

CREATE TABLE IF NOT EXISTS arena_votes (
    passage_slug VARCHAR(40) NOT NULL REFERENCES benchmark_passages(slug) ON DELETE CASCADE,
    flavor_slug VARCHAR(32) NOT NULL REFERENCES flavors(slug) ON DELETE CASCADE,
    winner_model_id VARCHAR(64) NOT NULL REFERENCES cost_rates(model_id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (passage_slug, flavor_slug)
);

-- Update v_cost_projections so empirical token/cost math uses real metered Gemini API runs only
CREATE OR REPLACE VIEW v_cost_projections AS
SELECT
    cr.model_id,
    cr.display_name,
    cr.tier,
    cr.input_per_1m_usd,
    cr.output_per_1m_usd,
    COUNT(tr.id) AS chapters_run,
    COALESCE(SUM(tr.verse_count), 0) AS verses_translated,
    COALESCE(SUM(tr.input_tokens), 0) AS total_input_tokens,
    COALESCE(SUM(tr.thought_tokens), 0) AS total_thought_tokens,
    COALESCE(SUM(tr.output_tokens), 0) AS total_output_tokens,
    ROUND(COALESCE(SUM(tr.standard_cost_usd + tr.decision_cost_usd), 0), 4) AS actual_spend_usd,
    CASE
        WHEN COALESCE(SUM(tr.verse_count), 0) > 0 THEN
            ROUND((SUM(tr.standard_cost_usd + tr.decision_cost_usd) / SUM(tr.verse_count)) * 7957, 2)
        ELSE NULL
    END AS projected_1_nt_standard_usd,
    CASE
        WHEN COALESCE(SUM(tr.verse_count), 0) > 0 THEN
            ROUND((SUM(tr.batch_cost_usd + tr.decision_cost_usd) / SUM(tr.verse_count)) * 7957, 2)
        ELSE NULL
    END AS projected_1_nt_batch_usd,
    CASE
        WHEN COALESCE(SUM(tr.verse_count), 0) > 0 THEN
            ROUND((SUM(tr.batch_cost_usd + tr.decision_cost_usd) / SUM(tr.verse_count)) * 31102, 2)
        ELSE NULL
    END AS projected_1_full_bible_batch_usd,
    CASE
        WHEN COALESCE(SUM(tr.verse_count), 0) > 0 THEN
            ROUND((SUM(tr.batch_cost_usd + tr.decision_cost_usd) / SUM(tr.verse_count)) * 31102 * 6, 2)
        ELSE NULL
    END AS projected_6_flavors_full_bible_batch_usd
FROM cost_rates cr
LEFT JOIN translation_runs tr
    ON tr.model_id = cr.model_id
    AND tr.status = 'completed'
    AND COALESCE(tr.interaction_id, '') != 'antigravity-local-seed'
    AND cr.model_id NOT IN ('gemini-decision-2', 'antigravity-carbon-seed')
GROUP BY cr.model_id, cr.display_name, cr.tier, cr.input_per_1m_usd, cr.output_per_1m_usd;

COMMIT;
