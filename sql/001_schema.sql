-- OpenBible Local PostgreSQL Schema (openbible_local)
-- Stores root Greek/Hebrew/Aramaic manuscripts, word-level morphology & syntax trees,
-- public-domain + private comparison Bibles, Flavor Creeds/Axioms, and Gemini run/cost telemetry.

BEGIN;

CREATE TABLE IF NOT EXISTS books (
    book_number SMALLINT PRIMARY KEY CHECK (book_number BETWEEN 1 AND 66),
    code VARCHAR(6) NOT NULL UNIQUE,
    osis_code VARCHAR(12) NOT NULL UNIQUE,
    name VARCHAR(64) NOT NULL UNIQUE,
    testament CHAR(2) NOT NULL CHECK (testament IN ('OT', 'NT')),
    chapter_count SMALLINT NOT NULL,
    verse_count INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS source_editions (
    code VARCHAR(24) PRIMARY KEY,
    name TEXT NOT NULL,
    language VARCHAR(8) NOT NULL, -- 'grc' (Koine Greek), 'heb' (Biblical Hebrew / Aramaic)
    testament CHAR(2) NOT NULL CHECK (testament IN ('OT', 'NT')),
    license TEXT NOT NULL,
    source_url TEXT NOT NULL,
    citation TEXT NOT NULL,
    loaded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS source_verses (
    edition_code VARCHAR(24) NOT NULL REFERENCES source_editions(code) ON DELETE CASCADE,
    book_number SMALLINT NOT NULL REFERENCES books(book_number),
    chapter SMALLINT NOT NULL,
    verse SMALLINT NOT NULL,
    raw_text TEXT NOT NULL,
    paragraph_break BOOLEAN NOT NULL DEFAULT FALSE,
    PRIMARY KEY (edition_code, book_number, chapter, verse)
);

CREATE INDEX IF NOT EXISTS idx_source_verses_lookup
    ON source_verses (book_number, chapter, edition_code, verse);

CREATE TABLE IF NOT EXISTS source_tokens (
    id BIGSERIAL PRIMARY KEY,
    edition_code VARCHAR(24) NOT NULL REFERENCES source_editions(code) ON DELETE CASCADE,
    book_number SMALLINT NOT NULL REFERENCES books(book_number),
    chapter SMALLINT NOT NULL,
    verse SMALLINT NOT NULL,
    token_index SMALLINT NOT NULL,
    surface TEXT NOT NULL,
    normalized TEXT,
    lemma TEXT,
    strongs TEXT,
    morph TEXT,
    pos TEXT,
    gloss TEXT,
    syntax_role TEXT,
    semantic_domain TEXT,
    referent TEXT,
    UNIQUE (edition_code, book_number, chapter, verse, token_index)
);

CREATE INDEX IF NOT EXISTS idx_source_tokens_chapter
    ON source_tokens (edition_code, book_number, chapter, verse, token_index);

CREATE TABLE IF NOT EXISTS reference_versions (
    code VARCHAR(24) PRIMARY KEY,
    name TEXT NOT NULL,
    language VARCHAR(12) NOT NULL DEFAULT 'en',
    license TEXT NOT NULL,
    is_private BOOLEAN NOT NULL DEFAULT FALSE,
    source_url TEXT,
    loaded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS reference_verses (
    version_code VARCHAR(24) NOT NULL REFERENCES reference_versions(code) ON DELETE CASCADE,
    book_number SMALLINT NOT NULL REFERENCES books(book_number),
    chapter SMALLINT NOT NULL,
    verse SMALLINT NOT NULL,
    text TEXT NOT NULL,
    PRIMARY KEY (version_code, book_number, chapter, verse)
);

CREATE INDEX IF NOT EXISTS idx_reference_verses_lookup
    ON reference_verses (book_number, chapter, version_code, verse);

CREATE TABLE IF NOT EXISTS flavors (
    slug VARCHAR(32) PRIMARY KEY,
    short_code VARCHAR(16) NOT NULL UNIQUE,
    display_name TEXT NOT NULL,
    tradition_family TEXT NOT NULL,
    source_edition_nt VARCHAR(24) NOT NULL REFERENCES source_editions(code),
    source_edition_ot VARCHAR(24) NOT NULL REFERENCES source_editions(code),
    target_reading_grade VARCHAR(24) NOT NULL,
    tagline TEXT NOT NULL,
    creed_summary TEXT NOT NULL,
    axioms JSONB NOT NULL DEFAULT '[]'::jsonb,
    glossary_rules JSONB NOT NULL DEFAULT '{}'::jsonb,
    forbidden_patterns JSONB NOT NULL DEFAULT '[]'::jsonb,
    authored_by_model VARCHAR(64) NOT NULL,
    sort_order SMALLINT NOT NULL DEFAULT 1,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS cost_rates (
    model_id VARCHAR(64) PRIMARY KEY,
    display_name TEXT NOT NULL,
    tier VARCHAR(32) NOT NULL,
    input_per_1m_usd NUMERIC(10, 4) NOT NULL,
    output_per_1m_usd NUMERIC(10, 4) NOT NULL,
    cached_per_1m_usd NUMERIC(10, 4) NOT NULL,
    batch_discount_factor NUMERIC(4, 2) NOT NULL DEFAULT 0.50,
    supports_free_tier BOOLEAN NOT NULL DEFAULT FALSE,
    notes TEXT,
    effective_date DATE NOT NULL DEFAULT '2026-12-01'
);

-- Pre-seed official December 2026 Gemini Developer API pricing
INSERT INTO cost_rates (
    model_id, display_name, tier,
    input_per_1m_usd, output_per_1m_usd, cached_per_1m_usd,
    batch_discount_factor, supports_free_tier, notes
) VALUES
    ('gemini-4-carbon', 'Gemini 4 Carbon', 'Frontier Reasoning', 4.0000, 20.0000, 0.2000, 0.50, FALSE, 'Dec 2026 standard rate ($2/$10 Batch/Flex). Supports low/medium/high thinking.'),
    ('gemini-4-neon', 'Gemini 4 Neon', 'Frontier Fast', 3.0000, 15.0000, 0.1500, 0.50, FALSE, 'Standard rate ($1.50/$7.50 Batch/Flex). Supports low/medium/high/xhigh thinking.'),
    ('gemini-helium', 'Gemini Helium', 'Efficient Daily Workhorse', 1.5000, 7.5000, 0.0750, 0.50, TRUE, 'Standard rate ($0.75/$3.75 Batch/Flex). Free tier available; minimal..xhigh thinking.'),
    ('gemini-3.5-flash-lite', 'Gemini 3.5 Flash-Lite', 'High-Throughput Lite', 0.1000, 0.4000, 0.0250, 0.50, TRUE, 'Ultra-low-cost baseline & high-volume checks.'),
    ('gemini-decision-2', 'Gemini Decision 2', 'Calibrated Rubric Scorer', 0.1000, 0.0000, 0.0000, 1.00, FALSE, 'v1beta Decisions API: 0 output tokens, calibrated rubric/noul probabilities.'),
    ('antigravity-carbon-seed', 'Antigravity Seed (Gemini 4 Carbon)', 'Local Interactive Seed', 0.0000, 0.0000, 0.0000, 1.00, TRUE, 'Authored directly inside Antigravity session ($0 API key spend).')
ON CONFLICT (model_id) DO UPDATE SET
    input_per_1m_usd = EXCLUDED.input_per_1m_usd,
    output_per_1m_usd = EXCLUDED.output_per_1m_usd,
    cached_per_1m_usd = EXCLUDED.cached_per_1m_usd,
    notes = EXCLUDED.notes;

CREATE TABLE IF NOT EXISTS translation_runs (
    id BIGSERIAL PRIMARY KEY,
    flavor_slug VARCHAR(32) NOT NULL REFERENCES flavors(slug) ON DELETE CASCADE,
    target_language_code VARCHAR(12) NOT NULL DEFAULT 'en',
    target_language_name TEXT NOT NULL DEFAULT 'Modern English',
    model_id VARCHAR(64) NOT NULL REFERENCES cost_rates(model_id),
    thinking_level VARCHAR(16) NOT NULL DEFAULT 'medium',
    source_edition_code VARCHAR(24) NOT NULL REFERENCES source_editions(code),
    book_number SMALLINT NOT NULL REFERENCES books(book_number),
    chapter SMALLINT NOT NULL,
    verse_count SMALLINT NOT NULL,
    blind_root_mode BOOLEAN NOT NULL DEFAULT TRUE,
    status VARCHAR(24) NOT NULL DEFAULT 'completed',
    input_tokens INTEGER NOT NULL DEFAULT 0,
    cached_tokens INTEGER NOT NULL DEFAULT 0,
    thought_tokens INTEGER NOT NULL DEFAULT 0,
    output_tokens INTEGER NOT NULL DEFAULT 0,
    total_tokens INTEGER NOT NULL DEFAULT 0,
    standard_cost_usd NUMERIC(12, 6) NOT NULL DEFAULT 0,
    batch_cost_usd NUMERIC(12, 6) NOT NULL DEFAULT 0,
    decision_input_tokens INTEGER NOT NULL DEFAULT 0,
    decision_cost_usd NUMERIC(12, 6) NOT NULL DEFAULT 0,
    avg_creed_score NUMERIC(5, 3),
    avg_creed_confidence NUMERIC(5, 3),
    latency_ms INTEGER NOT NULL DEFAULT 0,
    interaction_id TEXT,
    prompt_hash VARCHAR(64),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_translation_runs_lookup
    ON translation_runs (book_number, chapter, target_language_code, flavor_slug, model_id, created_at DESC);

CREATE TABLE IF NOT EXISTS translated_verses (
    run_id BIGINT NOT NULL REFERENCES translation_runs(id) ON DELETE CASCADE,
    flavor_slug VARCHAR(32) NOT NULL REFERENCES flavors(slug) ON DELETE CASCADE,
    target_language_code VARCHAR(12) NOT NULL DEFAULT 'en',
    model_id VARCHAR(64) NOT NULL,
    book_number SMALLINT NOT NULL REFERENCES books(book_number),
    chapter SMALLINT NOT NULL,
    verse SMALLINT NOT NULL,
    translated_text TEXT NOT NULL,
    creed_score NUMERIC(5, 3),      -- 0..3 rubric score from gemini-decision-2
    creed_confidence NUMERIC(5, 3), -- 0..1 clustering confidence
    on_topic_prob NUMERIC(5, 3),    -- 0..1 noul yes/no fidelity check
    PRIMARY KEY (run_id, verse)
);

CREATE INDEX IF NOT EXISTS idx_translated_verses_chapter
    ON translated_verses (book_number, chapter, target_language_code, flavor_slug, model_id);

-- View: Latest completed verse per (book, chapter, verse, language, flavor, model)
CREATE OR REPLACE VIEW v_latest_translations AS
SELECT DISTINCT ON (
    tv.book_number, tv.chapter, tv.verse,
    tv.target_language_code, tv.flavor_slug, tv.model_id
)
    tv.book_number,
    tv.chapter,
    tv.verse,
    tv.target_language_code,
    tv.flavor_slug,
    tv.model_id,
    tr.thinking_level,
    tr.source_edition_code,
    tr.blind_root_mode,
    tv.translated_text,
    tv.creed_score,
    tv.creed_confidence,
    tv.on_topic_prob,
    tv.run_id,
    tr.created_at
FROM translated_verses tv
JOIN translation_runs tr ON tr.id = tv.run_id
WHERE tr.status = 'completed'
ORDER BY
    tv.book_number, tv.chapter, tv.verse,
    tv.target_language_code, tv.flavor_slug, tv.model_id,
    tr.created_at DESC, tr.id DESC;

-- View: Per-model empirical cost & full NT / OT / Whole-Bible cost projections
-- NT = 7,957 verses; OT = 23,145 verses; Whole Bible = 31,102 verses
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
    AND tr.model_id NOT IN ('gemini-decision-2', 'antigravity-carbon-seed')
GROUP BY cr.model_id, cr.display_name, cr.tier, cr.input_per_1m_usd, cr.output_per_1m_usd;

COMMIT;
