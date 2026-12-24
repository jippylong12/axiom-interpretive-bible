-- OpenBible Migration 003: Track service_tier ('standard' vs 'flex' 50%-off tier) in actual spend

BEGIN;

ALTER TABLE translation_runs
    ADD COLUMN IF NOT EXISTS service_tier VARCHAR(16) NOT NULL DEFAULT 'standard';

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
    ROUND(
        COALESCE(
            SUM(
                (CASE WHEN tr.service_tier IN ('flex', 'batch') THEN tr.batch_cost_usd ELSE tr.standard_cost_usd END)
                + tr.decision_cost_usd
            ),
            0
        ),
        4
    ) AS actual_spend_usd,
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
