-- OpenBible Migration 004: 66-Book Versification Alignment Catalog & Book Audit Tracking Ledger

BEGIN;

CREATE TABLE IF NOT EXISTS versification_alignments (
    id BIGSERIAL PRIMARY KEY,
    testament CHAR(2) NOT NULL CHECK (testament IN ('OT', 'NT')),
    edition_code VARCHAR(24) NOT NULL REFERENCES source_editions(code),
    alignment_type VARCHAR(32) NOT NULL, -- 'nt_clause_split', 'nt_verse_renumber', 'nt_critical_omission', 'ot_wlc_shift'
    book_number SMALLINT NOT NULL REFERENCES books(book_number),
    source_ref VARCHAR(32) NOT NULL,
    english_ref VARCHAR(32) NOT NULL,
    applied_to_source BOOLEAN NOT NULL DEFAULT FALSE,
    notes TEXT,
    UNIQUE (edition_code, alignment_type, source_ref, english_ref)
);

CREATE INDEX IF NOT EXISTS idx_versification_book
    ON versification_alignments (book_number, testament, alignment_type);

CREATE TABLE IF NOT EXISTS book_audits (
    id BIGSERIAL PRIMARY KEY,
    book_number SMALLINT NOT NULL REFERENCES books(book_number),
    flavor_slug VARCHAR(32) NOT NULL REFERENCES flavors(slug) ON DELETE CASCADE,
    model_id VARCHAR(64) NOT NULL DEFAULT 'gemini-4-carbon',
    target_language_code VARCHAR(12) NOT NULL DEFAULT 'en',
    audit_status VARCHAR(24) NOT NULL DEFAULT 'auto_checked'
        CHECK (audit_status IN ('pending', 'auto_checked', 'agent_reviewed', 'human_approved', 'needs_fix')),
    verses_expected INTEGER NOT NULL DEFAULT 0,
    verses_translated INTEGER NOT NULL DEFAULT 0,
    automated_issues INTEGER NOT NULL DEFAULT 0,
    findings_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    agent_notes TEXT,
    axioms_adjusted TEXT,
    audited_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (book_number, flavor_slug, model_id, target_language_code)
);

CREATE INDEX IF NOT EXISTS idx_book_audits_lookup
    ON book_audits (book_number, target_language_code, model_id, flavor_slug);

COMMIT;
