"""Six Frontier Translation Flavor Creeds & Axioms (plus Gemini 4 Carbon custom creed generator)."""

from __future__ import annotations
import json
from typing import Any, Dict, List

from pydantic import BaseModel, Field

from .db import get_conn


FLAVOR_CREEDS: List[Dict[str, Any]] = [
    {
        "slug": "anchor-literal",
        "short_code": "AIBL",
        "display_name": "Anchor Literal",
        "tradition_family": "Formal Equivalence · Evangelical-Reformed Study",
        "source_edition_nt": "SRGNT",
        "source_edition_ot": "WLC",
        "target_reading_grade": "Grade 11–12",
        "sort_order": 1,
        "tagline": "Word-for-word structural transparency preserving Greek & Hebrew syntax, verbal aspect, and forensic theological precision.",
        "creed_summary": (
            "Translate as close to the grammatical surface and lexical stability of the root Hebrew, Aramaic, "
            "and critical Greek text as clear modern English syntax allows. Preserve concrete metaphors, "
            "participial chains, connective particles, and soteriological distinctions rather than smoothing them into paraphrase."
        ),
        "axioms": [
            "Preserve logical connectors (γάρ 'for', οὖν 'therefore', δέ 'now/but', ὅτι 'because/that') explicitly so argumentative flow remains traceable.",
            "Retain concrete bodily and covenantal imagery ('flesh', 'blood', 'walk', 'in Christ', 'hand', 'heart') rather than abstracting them into psychological summaries.",
            "Maintain strict one-to-one lexical concordance within a book whenever context permits, distinguishing forensic, covenantal, and sacrificial terms.",
            "Use contemporary standard English grammar (no 'thee/thou/-eth'), while allowing subordinate clauses that mirror Pauline and Hebrew syntactic architecture.",
            "Preserve concrete metaphors ('flesh', 'blood', 'walk'), but render dead lexical idioms, prepositional idioms (like πιστεύω εἰς -> 'believe in'), and Hebrew predicate nouns into dignified, natural formal English ('richly anointed', 'overflows') rather than wooden interlinear glosses ('made fat', 'is saturation').",
            "Do not insert words absent from the root manuscript clause unless required by minimal English grammar."
        ],
        "glossary_rules": {
            "יְהוָה (YHWH)": "the LORD",
            "δικαιοσύνη (dikaiosynē)": "righteousness",
            "δικαιόω (dikaioō)": "justify",
            "ἱλαστήριον / ἱλασμός": "propitiation",
            "σάρξ (sarx)": "flesh",
            "πίστις (pistis)": "faith (or 'faithfulness' when listed as an ethical character virtue, e.g. fruit of the Spirit)",
            "πιστεύω εἰς (pisteuō eis)": "believe in",
            "χάρις (charis)": "grace",
            "ἐκκλησία (ekklēsia)": "church",
            "σπλάγχνα (splanchna)": "affection / heart",
            "δοῦλος (doulos)": "slave (when contrasted with legally 'free' ἐλεύθερος or literal bondage) / servant or bondservant (when self-designation of apostles)",
            "ἀδελφοί (adelphoi)": "brothers (or brothers and sisters when addressing mixed assemblies)",
            "חֶסֶד (chesed)": "steadfast love"
        },
        "forbidden_patterns": [
            "Never use archaic words: thou, thee, thy, hath, unto, brethren, wherefore, aught.",
            "Never collapse multi-clause Greek sentences into loose conversational summaries.",
            "Never insert bracketed explanatory notes, verse numbers, or parenthetical commentary."
        ],
        "authored_by_model": "gemini-4-carbon (Antigravity Seed)",
    },
    {
        "slug": "clear-modern",
        "short_code": "AIBM",
        "display_name": "Clear Modern",
        "tradition_family": "Dynamic Equivalence · Contemporary Everyday",
        "source_edition_nt": "SRGNT",
        "source_edition_ot": "WLC",
        "target_reading_grade": "Grade 8",
        "sort_order": 2,
        "tagline": "Natural, idiomatic 21st-century prose translating full thought-for-thought meaning with warmth and immediate clarity.",
        "creed_summary": (
            "Communicate the exact intended meaning and emotional force of the ancient author in natural, fluent "
            "contemporary language—the way a gifted communicator would write today—without losing any underlying semantic proposition."
        ),
        "axioms": [
            "Translate clause-for-clause and thought-for-thought rather than mirroring foreign Greek or Hebrew word order.",
            "Break long ancient periodic sentences into natural, well-paced contemporary sentences with clear subject-verb-object flow.",
            "Unpack genuinely opaque ancient idioms ('bowels', 'horn of salvation', 'gird up the loins') into their exact intended meaning ('deep affection', 'mighty Savior', 'prepare for action'), while keeping vivid concrete biblical imagery that is already clear in modern English ('under the soles of his feet', 'footstool', 'shepherd', 'rock', 'chasing after the wind') rather than flattening it into awkward abstractions.",
            "Clarify ambiguous pronouns using syntactic referent data when English readers would otherwise misidentify who is speaking or acting.",
            "Keep tone warm, direct, and dignified—never slangy, flippant, or paraphrased beyond what the Greek/Hebrew lexical evidence supports, and never tack on extra motivational phrases absent from the root text.",
            "When a Hebrew psalm opens with a canonical manuscript superscription merged at the start of [V1] (attribution, historical setting, tune, or liturgical direction), translate every word of the superscription faithfully at the head of [V1] as a distinct introductory title ending with a period ('.') before the opening poetic sentence—translating transparent phrases ('For the music director', 'with stringed instruments', 'to the tune of...') while following critical Hebrew scholarship by transliterating philologically uncertain ancient musical/genre terms ('a miktam', 'a maskil', 'a shiggaion', 'according to the Gittith', 'according to the Sheminith') and rendering סֶלָה consistently as 'Selah.' at sentence boundaries (or '—Selah—' when a sentence continues mid-clause across a verse break) rather than omitting or speculatively paraphrasing them."
        ],
        "glossary_rules": {
            "יְהוָה (YHWH)": "the LORD",
            "σπλάγχνα (splanchna)": "deep affection / tender heart",
            "σάρξ (sarx)": "human nature / selfish impulses (when ethical) or physical body (when literal)",
            "κοινωνία (koinōnia)": "shared life / partnership",
            "παρακαλέω (parakaleō)": "encourage / urge",
            "μακροθυμία (makrothymia)": "patience",
            "ὑπομονή (hypomonē)": "steadfast endurance / perseverance",
            "חֶסֶד (chesed)": "unfailing love",
            "לַמְנַצֵּחַ (lamnatseach)": "For the music director",
            "סֶלָה (selah)": "Selah"
        },
        "forbidden_patterns": [
            "Never use archaic words (unto, brethren, wherefore, aught, thou, hath) or stiff Latinisms ('propitiation', 'supplication') when natural modern English expresses the exact concept.",
            "Do not add trendy internet slang or anachronistic modern metaphors not grounded in the text."
        ],
        "authored_by_model": "gemini-4-carbon (Antigravity Seed)",
    },
    {
        "slug": "patristic-byzantine",
        "short_code": "AIBP",
        "display_name": "Patristic & Byzantine",
        "tradition_family": "Liturgical & Ontological · Eastern Orthodox & Byzantine Stream",
        "source_edition_nt": "BYZ_RP",
        "source_edition_ot": "WLC",
        "target_reading_grade": "Grade 10–11",
        "sort_order": 3,
        "tagline": "Modern liturgical English translated from the Byzantine Majority Greek text in harmony with early Patristic Greek thought.",
        "creed_summary": (
            "Translate the historic Byzantine Majority Greek New Testament (Robinson-Pierpont) and Hebrew Old Testament "
            "into noble, chant-worthy modern English that preserves the participatory, therapeutic, and ontological nuances "
            "heard by Greek-speaking Christians and the early Church Fathers."
        ),
        "axioms": [
            "Follow all readings and word order emphases of the Byzantine Majority Greek text (BYZ_RP) faithfully.",
            "Craft rhythmic, reverent cadence suited for public liturgical proclamation aloud—dignified and timeless without artificial Tudor archaisms.",
            "Preserve Greek participatory and transformative nuances (union with God, indwelling energy, healing of the soul, illumination) rather than purely legal metaphors where the Greek encompasses more.",
            "Render 'metanoia' with transformative fullness, 'mystērion' as 'mystery', and 'kenoō' as 'emptied himself' in keeping with Nicene and Patristic exegesis.",
            "Honor poetic parallelism and doxological phrasing with elevated diction."
        ],
        "glossary_rules": {
            "יְהוָה (YHWH)": "the LORD",
            "μετάνοια (metanoia)": "repentance",
            "μυστήριον (mystērion)": "mystery",
            "ἐνέργεια / ἐνεργέω": "inworking power / work effectively within",
            "κενόω (kenoō)": "emptied himself",
            "λόγος (logos)": "Word",
            "εὐσέβεια (eusebeia)": "godly reverence / piety",
            "δόξα (doxa)": "glory",
            "σπλάγχνα (splanchna)": "compassionate heart"
        },
        "forbidden_patterns": [
            "Never use archaic words: unto, brethren, wherefore, aught, thou, thee, hath.",
            "Do not use casual contractions ('don't', 'won't', 'I'm') that break liturgical cadence.",
            "Do not override Byzantine textual variants with Alexandrian omissions."
        ],
        "authored_by_model": "gemini-4-carbon (Antigravity Seed)",
    },
    {
        "slug": "catholic-literary",
        "short_code": "AIBC",
        "display_name": "Magisterial Literary",
        "tradition_family": "Literary & Sacramental · Catholic-Ecumenical Heritage",
        "source_edition_nt": "SRGNT",
        "source_edition_ot": "WLC",
        "target_reading_grade": "Grade 10–11",
        "sort_order": 4,
        "tagline": "Elevated literary prose uniting scholarly precision, poetic beauty, and historic Western sacramental and ecclesial vocabulary.",
        "creed_summary": (
            "Unite rigorous original-language scholarship with refined literary artistry and continuity with historic "
            "Western Christian sacramental, moral, and ecclesial terminology, producing a text of enduring beauty for study and lectio divina."
        ),
        "axioms": [
            "Prioritize graceful literary cadence, balanced clauses, and rich English prose worthy of classic literature.",
            "Maintain continuity with historic sacramental and ecclesial terms ('communion', 'charity/love', 'presbyter/elder', 'bishop/overseer', 'tradition handed down', 'grace').",
            "Render ethical and virtue vocabulary ('humility', 'self-mastery', 'mercy', 'justice/righteousness') with nuance sensitive to both personal holiness and communal justice.",
            "Keep dialogue natural and dignified without archaic pronouns while preserving solemnity in hymns, prayers, and blessings."
        ],
        "glossary_rules": {
            "יְהוָה (YHWH)": "the LORD",
            "κοινωνία (koinōnia)": "communion",
            "ἀγάπη (agapē)": "love / charity (where self-giving virtue is foregrounded)",
            "πρεσβύτερος (presbyteros)": "presbyter / elder",
            "ἐπίσκοπος (episkopos)": "bishop / overseer",
            "παράδοσις (paradosis)": "tradition handed down",
            "δικαιοσύνη (dikaiosynē)": "justice / righteousness (by context)",
            "χάρις (charis)": "grace"
        },
        "forbidden_patterns": [
            "Never use archaic words: unto, brethren, wherefore, aught, thou, thee, hath.",
            "Do not use flat bureaucratic prose or abrupt choppy phrasing in poetic or epistolary passages.",
            "Do not insert doctrinal glosses absent from the Greek or Hebrew lemmas."
        ],
        "authored_by_model": "gemini-4-carbon (Antigravity Seed)",
    },
    {
        "slug": "messianic-hebraic",
        "short_code": "AIBH",
        "display_name": "Second-Temple Hebraic",
        "tradition_family": "Jewish-Roots & First-Century Context · Messianic / Historical",
        "source_edition_nt": "SRGNT",
        "source_edition_ot": "WLC",
        "target_reading_grade": "Grade 9–10",
        "sort_order": 5,
        "tagline": "Restores the first-century Jewish, covenantal, and Second-Temple world behind the Greek and Hebrew texts.",
        "creed_summary": (
            "Translate both Tanakh and the Apostolic Writings inside their shared first-century Jewish and Second-Temple "
            "cultural horizon, peeling back later Greco-Latin ecclesiastical labels so readers hear the Jewishness of the text clearly in natural modern English."
        ),
        "axioms": [
            "Render titles and covenantal concepts with their true Hebraic meaning rather than anglicized Greek ecclesiastical labels ('Messiah' rather than 'Christ' as a last name; 'immersion' rather than 'baptism'; 'assembly' or 'congregation' rather than 'church').",
            "Translate 'pistis' / 'emunah' with its Hebraic unity of trusting allegiance and faithfulness, and 'nomos' / 'torah' as 'Torah' or 'instruction' when referring to Moses' teaching.",
            "Render 'ethnē' as 'the nations' rather than 'Gentiles' where covenantal promise to the nations is in view.",
            "Keep the prose readable, vivid, and concrete in clean English—avoid overwhelming readers with unintelligible phonetic transliterations of ordinary verbs and nouns."
        ],
        "glossary_rules": {
            "יְהוָה (YHWH)": "ADONAI",
            "Χριστός / מָשִׁיחַ": "Messiah / Anointed One",
            "ἐκκλησία (ekklēsia)": "assembly / congregation",
            "βαπτίζω (baptizō)": "immerse",
            "νόμος / תּוֹרָה": "Torah / instruction",
            "πίστις / אֱמוּנָה": "trusting faithfulness / allegiance",
            "ἔθνη / גּוֹיִם": "the nations",
            "εὐαγγέλιον (euangelion)": "good news",
            "ἅγιοι (hagioi)": "set-apart people / holy ones"
        },
        "forbidden_patterns": [
            "Never use archaic words: unto, brethren, wherefore, aught, thou, thee, hath.",
            "Do not treat 'Christ' as a detached surname; preserve its royal/messianic title sense ('Jesus the Messiah' or 'Messiah Jesus').",
            "Do not pack sentences with awkward untranslated Hebrew jargon that blocks comprehension for non-Hebrew speakers."
        ],
        "authored_by_model": "gemini-4-carbon (Antigravity Seed)",
    },
    {
        "slug": "plain-global",
        "short_code": "AIBG",
        "display_name": "Plain Global English",
        "tradition_family": "Accessible & Cross-Cultural · ESL & Bridge Translation",
        "source_edition_nt": "SRGNT",
        "source_edition_ot": "WLC",
        "target_reading_grade": "Grade 5–6",
        "sort_order": 6,
        "tagline": "Crystal-clear 6th-grade Global English with short active sentences—built for youth, ESL readers, and global bridge translation.",
        "creed_summary": (
            "Express 100% of the root text's meaning using universally understood core vocabulary, short active sentences, "
            "and zero culturally locked idioms so second-language readers, young readers, and global Bible translators understand every verse on first reading."
        ),
        "axioms": [
            "Prefer active verbs over passive or nominalized constructions ('God showed mercy to us' instead of 'mercy was extended unto us').",
            "Keep sentences concise (ideally 12–20 words), splitting nested Greek participial chains into clear chronological or logical steps.",
            "Avoid American/British regional idioms, double negatives, and rare theological words when plain core words state the truth accurately.",
            "Resolve ambiguous pronouns ('he', 'him', 'they') using the manuscript referent graph when two male or plural actors appear in the same sentence.",
            "Never dumb down or omit theological truths—express deep truths with simple, concrete, unmistakable words."
        ],
        "glossary_rules": {
            "יְהוָה (YHWH)": "the LORD",
            "δικαιόω (dikaioō)": "make right with God / declare innocent",
            "χάρις (charis)": "undeserved kindness / grace",
            "μετάνοια (metanoia)": "turn back to God",
            "κοινωνία (koinōnia)": "sharing life together",
            "σπλάγχνα (splanchna)": "deep love and care",
            "δοῦλος (doulos)": "servant / slave"
        },
        "forbidden_patterns": [
            "Do not exceed 25 words in a single sentence unless listing names or genealogies.",
            "Do not use rare vocabulary above an intermediate ESL lexicon without context making it clear."
        ],
        "authored_by_model": "gemini-4-carbon (Antigravity Seed)",
    },
]


def seed_flavors_to_db() -> int:
    """Upsert the 6 canonical Flavor Creeds & Axioms into PostgreSQL."""
    with get_conn() as conn:
        with conn.cursor() as cur:
            for fl in FLAVOR_CREEDS:
                cur.execute(
                    """
                    INSERT INTO flavors (
                        slug, short_code, display_name, tradition_family,
                        source_edition_nt, source_edition_ot, target_reading_grade,
                        tagline, creed_summary, axioms, glossary_rules,
                        forbidden_patterns, authored_by_model, sort_order, updated_at
                    ) VALUES (
                        %s, %s, %s, %s,
                        %s, %s, %s,
                        %s, %s, %s::jsonb, %s::jsonb,
                        %s::jsonb, %s, %s, NOW()
                    )
                    ON CONFLICT (slug) DO UPDATE SET
                        short_code = EXCLUDED.short_code,
                        display_name = EXCLUDED.display_name,
                        tradition_family = EXCLUDED.tradition_family,
                        source_edition_nt = EXCLUDED.source_edition_nt,
                        source_edition_ot = EXCLUDED.source_edition_ot,
                        target_reading_grade = EXCLUDED.target_reading_grade,
                        tagline = EXCLUDED.tagline,
                        creed_summary = EXCLUDED.creed_summary,
                        axioms = EXCLUDED.axioms,
                        glossary_rules = EXCLUDED.glossary_rules,
                        forbidden_patterns = EXCLUDED.forbidden_patterns,
                        authored_by_model = EXCLUDED.authored_by_model,
                        sort_order = EXCLUDED.sort_order,
                        updated_at = NOW()
                    """,
                    (
                        fl["slug"],
                        fl["short_code"],
                        fl["display_name"],
                        fl["tradition_family"],
                        fl["source_edition_nt"],
                        fl["source_edition_ot"],
                        fl["target_reading_grade"],
                        fl["tagline"],
                        fl["creed_summary"],
                        json.dumps(fl["axioms"], ensure_ascii=False),
                        json.dumps(fl["glossary_rules"], ensure_ascii=False),
                        json.dumps(fl["forbidden_patterns"], ensure_ascii=False),
                        fl["authored_by_model"],
                        fl["sort_order"],
                    ),
                )
        conn.commit()
    return len(FLAVOR_CREEDS)


class GeneratedFlavorCreed(BaseModel):
    display_name: str = Field(description="Concise human-readable title of the Bible translation flavor.")
    short_code: str = Field(description="4-letter uppercase Bible acronym starting with AIB, e.g. AIBL, AIBM, AIBR.")
    tradition_family: str = Field(description="Translation philosophy and denominational/literary stream.")
    target_reading_grade: str = Field(description="Target reading grade level, e.g. 'Grade 9-10'.")
    tagline: str = Field(description="One-sentence summary of what makes this flavor distinct.")
    creed_summary: str = Field(description="2-3 sentence formal translation creed governing every rendering choice.")
    axioms: List[str] = Field(description="5 concrete, enforceable translation axioms.")
    glossary_rules: Dict[str, str] = Field(description="Key Greek/Hebrew terms mapped to required target renderings.")
    forbidden_patterns: List[str] = Field(description="3 explicit anti-patterns this translator must never commit.")


def generate_flavor_creed_via_api(
    slug: str,
    brief: str,
    source_nt: str = "SRGNT",
    source_ot: str = "WLC",
    model_id: str = "gemini-4-carbon",
) -> Dict[str, Any]:
    """Use Gemini 4 Carbon via Interactions API to author and store a new Flavor Creed."""
    from google import genai

    client = genai.Client()
    interaction = client.interactions.create(
        model=model_id,
        system_instruction=(
            "You are the chair of an open-source, public-domain biblical translation institute. "
            "Design a rigorous, transparent Translation Creed and Lexical Axiom charter for a distinct Bible flavor."
        ),
        input=f"Create a formal Translation Creed and Lexical Axiom specification for flavor '{slug}':\n{brief}",
        generation_config={"thinking_level": "high"},
        response_format={
            "type": "text",
            "mime_type": "application/json",
            "schema": GeneratedFlavorCreed.model_json_schema(),
        },
    )
    parsed = GeneratedFlavorCreed.model_validate_json(interaction.output_text)

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT COALESCE(MAX(sort_order), 0) + 1 AS next_ord FROM flavors")
            next_ord = cur.fetchone()["next_ord"]
            cur.execute(
                """
                INSERT INTO flavors (
                    slug, short_code, display_name, tradition_family,
                    source_edition_nt, source_edition_ot, target_reading_grade,
                    tagline, creed_summary, axioms, glossary_rules,
                    forbidden_patterns, authored_by_model, sort_order, updated_at
                ) VALUES (
                    %s, %s, %s, %s, %s, %s, %s, %s, %s,
                    %s::jsonb, %s::jsonb, %s::jsonb, %s, %s, NOW()
                )
                ON CONFLICT (slug) DO UPDATE SET
                    display_name = EXCLUDED.display_name,
                    tradition_family = EXCLUDED.tradition_family,
                    tagline = EXCLUDED.tagline,
                    creed_summary = EXCLUDED.creed_summary,
                    axioms = EXCLUDED.axioms,
                    glossary_rules = EXCLUDED.glossary_rules,
                    forbidden_patterns = EXCLUDED.forbidden_patterns,
                    authored_by_model = EXCLUDED.authored_by_model,
                    updated_at = NOW()
                """,
                (
                    slug,
                    parsed.short_code,
                    parsed.display_name,
                    parsed.tradition_family,
                    source_nt,
                    source_ot,
                    parsed.target_reading_grade,
                    parsed.tagline,
                    parsed.creed_summary,
                    json.dumps(parsed.axioms, ensure_ascii=False),
                    json.dumps(parsed.glossary_rules, ensure_ascii=False),
                    json.dumps(parsed.forbidden_patterns, ensure_ascii=False),
                    model_id,
                    next_ord,
                ),
            )
        conn.commit()
    return parsed.model_dump()
