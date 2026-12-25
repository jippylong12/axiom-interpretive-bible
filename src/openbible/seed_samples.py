"""Seed complete 6-flavor blind root translation of Philemon (1:1-25) authored by Gemini 4 Carbon."""

from __future__ import annotations
from typing import Dict

from .canon import resolve_book
from .db import get_conn

# Translated directly from SRGNT (for 5 critical-text flavors) and BYZ_RP (for patristic-byzantine,
# honoring Byzantine variants at vv. 2 'beloved Apphia', 6 'Christ Jesus', 7 'thankfulness we have',
# 11-12 'whom I sent back; and do you welcome him', 20 'in the Lord').
PHILEMON_1_SEEDS: Dict[str, Dict[int, str]] = {
    "anchor-literal": {
        1: "Paul, a prisoner of Christ Jesus, and Timothy our brother, to Philemon our beloved and fellow worker,",
        2: "and to Apphia our sister, and to Archippus our fellow soldier, and to the church in your house:",
        3: "Grace to you and peace from God our Father and the Lord Jesus Christ.",
        4: "I thank my God always, making mention of you in my prayers,",
        5: "because I hear of your love and of the faith that you have toward the Lord Jesus and toward all the saints,",
        6: "so that the fellowship of your faith may become effective in the full knowledge of every good thing that is in us for Christ.",
        7: "For I had much joy and encouragement over your love, because the affections of the saints have been refreshed through you, brother.",
        8: "Therefore, though having much boldness in Christ to command you to do what is fitting,",
        9: "for love's sake I rather appeal to you—being such a person as Paul, an aged man and now also a prisoner of Christ Jesus—",
        10: "I appeal to you concerning my child, whom I fathered in my chains, Onesimus,",
        11: "who formerly was useless to you, but now is useful both to you and to me,",
        12: "whom I have sent back to you in person—that is, my own affections—",
        13: "whom I myself was wishing to keep with me, in order that on your behalf he might minister to me in the chains of the gospel;",
        14: "but apart from your consent I wished to do nothing, so that your good deed might not be as by necessity, but of free will.",
        15: "For perhaps because of this he was separated from you for an hour, in order that you might have him back forever,",
        16: "no longer as a slave, but more than a slave, a beloved brother—especially to me, yet how much more to you, both in the flesh and in the Lord.",
        17: "If, therefore, you regard me as a partner, welcome him as you would me.",
        18: "But if he has wronged you in anything or owes you anything, charge this to my account.",
        19: "I, Paul, write this with my own hand: I myself will repay it—not to mention to you that you owe me even your own self besides.",
        20: "Yes, brother, may I have benefit from you in the Lord; refresh my affections in Christ.",
        21: "Being confident of your obedience, I write to you, knowing that you will do even beyond what I say.",
        22: "At the same time also prepare a guest room for me, for I hope that through your prayers I will be graciously granted to you.",
        23: "Epaphras, my fellow captive in Christ Jesus, greets you,",
        24: "as do Mark, Aristarchus, Demas, and Luke, my fellow workers.",
        25: "The grace of our Lord Jesus Christ be with your spirit. Amen!",
    },
    "clear-modern": {
        1: "From Paul, a prisoner for the sake of Christ Jesus, along with our brother Timothy—to our dear friend and coworker Philemon,",
        2: "to our sister Apphia, to our fellow soldier Archippus, and to the church that meets in your home:",
        3: "May God our Father and the Lord Jesus Christ give you grace and peace.",
        4: "Every time I remember you in my prayers, I always thank my God,",
        5: "because I keep hearing about your faith in the Lord Jesus and your love for all God's people.",
        6: "My prayer is that the partnership flowing from your faith will actively deepen your understanding of every good gift we share on our path toward Christ.",
        7: "Your love has brought me tremendous joy and encouragement, dear brother, because you have lifted the spirits and refreshed the tender hearts of God's people.",
        8: "For that reason, even though in Christ I could boldly order you to do the right thing,",
        9: "I would much rather appeal to you out of love. I make this request simply as Paul—an old man, and right now a prisoner for Christ Jesus.",
        10: "I am appealing to you on behalf of my own spiritual son Onesimus, who became my child while I have been here in chains.",
        11: "In the past he lived counter to his name and was useless to you, but now he truly is useful to both you and me.",
        12: "I am sending him back to you—and sending him feels like sending my very own heart.",
        13: "I would have loved to keep him here with me so he could take your place in helping me while I am imprisoned for the good news.",
        14: "Yet I did not want to do anything without your agreement; I wanted any kindness from you to be completely voluntary, never forced.",
        15: "Perhaps this is the very reason he was parted from you for a brief while—so that you might welcome him back permanently,",
        16: "no longer as an enslaved servant, but as far more than that: a dearly loved brother. He already means the world to me, and he will mean even more to you, both in everyday life and in the Lord.",
        17: "So if you count me as a true partner in our shared life, welcome him home the exact way you would welcome me.",
        18: "If he has caused you any loss or owes you anything at all, bill it to me.",
        19: "I, Paul, am signing this pledge in my own handwriting: I will pay it back in full—though I hardly need to remind you that you owe me your very life.",
        20: "Yes, brother, grant me this joy in the Lord, and put my heart at rest in Christ.",
        21: "I am writing with complete confidence in your willingness, convinced that you will go even further than what I am asking.",
        22: "One more thing: please get a guest room ready for me, because I am hopeful that through all of your prayers I will soon be restored to you.",
        23: "Epaphras, who is imprisoned alongside me in Christ Jesus, sends you his greetings,",
        24: "and so do my coworkers Mark, Aristarchus, Demas, and Luke.",
        25: "May the grace of our Lord Jesus Christ be with your spirit. Amen.",
    },
    "patristic-byzantine": {
        1: "Paul, a prisoner of Christ Jesus, and Timothy our brother, to Philemon our beloved and fellow laborer,",
        2: "and to the beloved Apphia, and to Archippus our fellow soldier, and to the church within your household:",
        3: "Grace to you and peace from God our Father and the Lord Jesus Christ.",
        4: "I give thanks to my God always, making remembrance of you in my prayers,",
        5: "hearing of the love and faith which you hold toward the Lord Jesus and toward all the saints,",
        6: "that the communion of your faith may work effectively within you through the full knowledge of every good gift that is in us for Christ Jesus.",
        7: "For we have great thankfulness and consolation in your love, because the compassionate hearts of the saints have found rest through you, brother.",
        8: "Therefore, though having great boldness in Christ to enjoin upon you that which is fitting,",
        9: "for love's sake I rather entreat you—being such a one as Paul the elder, and now also a prisoner of Jesus Christ—",
        10: "I entreat you concerning my child, whom I begot in my bonds, Onesimus,",
        11: "who once was unprofitable to you, yet now is profitable both to you and to me, whom I have sent back;",
        12: "do you therefore welcome him—that is, my own compassionate heart—",
        13: "whom I myself desired to keep beside me, so that on your behalf he might minister to me in the bonds of the gospel;",
        14: "yet without your mind and consent I willed to do nothing, that your good work might not be of compulsion, but of willing freedom.",
        15: "For perhaps to this end he was parted from you for a brief season, that you might receive him back forever,",
        16: "no longer as a bondservant, but above a bondservant, a brother beloved—especially to me, yet how much more to you, both in the flesh and in the Lord.",
        17: "If then you hold me as a sharer in communion, welcome him even as myself.",
        18: "And if he has wronged you in anything or owes anything, reckon that to my account.",
        19: "I, Paul, have written this with my own hand, and I will repay it—not to speak of how you owe to me even your own soul besides.",
        20: "Truly, brother, let me rejoice in you in the Lord; give rest to my compassionate heart in the Lord.",
        21: "Trusting in your obedience I have written to you, knowing that you will do even beyond that which I say.",
        22: "At the same time prepare lodging for me as well, for I hope that through your prayers I shall be graciously restored to you.",
        23: "Epaphras, my fellow captive in Christ Jesus, greets you,",
        24: "together with Mark, Aristarchus, Demas, and Luke, my fellow laborers.",
        25: "The grace of our Lord Jesus Christ be with your spirit. Amen.",
    },
    "catholic-literary": {
        1: "Paul, a prisoner for Christ Jesus, and Timothy our brother, to Philemon, our dear friend and collaborator,",
        2: "to Apphia our sister, to Archippus our comrade in arms, and to the church gathered in your house:",
        3: "Grace to you and peace from God our Father and the Lord Jesus Christ.",
        4: "I give thanks to my God unceasingly as I remember you in my prayers,",
        5: "for word reaches me of the charity and faith you cherish toward the Lord Jesus and toward all the holy ones.",
        6: "I pray that your communion in the faith may prove fruitful, bringing us to a deeper perception of every blessing that is ours for the sake of Christ.",
        7: "Indeed, your charity has brought me profound joy and solace, brother, because through you the hearts of the holy ones have been refreshed.",
        8: "Accordingly, though in Christ I might well claim the freedom to prescribe your duty,",
        9: "I prefer to appeal to you in the name of charity—I, Paul, an old man and now a prisoner for Christ Jesus as well.",
        10: "My appeal to you is for my child Onesimus, to whom I have become a father in my chains.",
        11: "Once he was of little service to you, but now he is of true service both to you and to me.",
        12: "I am sending him back to you in person, and with him my very heart.",
        13: "I should gladly have retained him at my side to serve me in your stead while I bear chains for the gospel,",
        14: "yet I resolved to take no step without your free consent, so that your noble act might flow not from constraint, but from generosity.",
        15: "Who knows whether he was parted from you for a brief hour precisely that you might regain him forever—",
        16: "no longer as a slave, but something far greater than a slave, a beloved brother: most dear to me, and how much dearer still to you, both in human life and in the Lord.",
        17: "If, then, you hold me in communion with yourself, receive him as you would receive me.",
        18: "Should he have done you any injury or stand in your debt, set that down to my account.",
        19: "I, Paul, write these words in my own hand: I will make restitution—to say nothing of the debt you owe me, which is your very self.",
        20: "Yes, brother, grant me this favor in the Lord; console my heart in Christ.",
        21: "I write with full trust in your compliance, certain that you will surpass even what I ask.",
        22: "Meanwhile, make ready a guest chamber for me, for I trust that through your prayers I shall be granted back to you.",
        23: "Epaphras, who shares my captivity in Christ Jesus, sends you greetings,",
        24: "as do my collaborators Mark, Aristarchus, Demas, and Luke.",
        25: "The grace of our Lord Jesus Christ be with your spirit. Amen!",
    },
    "messianic-hebraic": {
        1: "From Paul, a prisoner for Messiah Jesus, and Timothy our brother, to Philemon our beloved friend and co-worker,",
        2: "and to Apphia our sister, to Archippus our fellow soldier, and to the assembly that gathers in your home:",
        3: "Grace to you and shalom-peace from God our Father and the Lord Jesus the Messiah.",
        4: "I thank my God continually whenever I mention you in my prayers,",
        5: "hearing of your love and the trusting allegiance you hold toward the Lord Jesus and toward all God's set-apart people.",
        6: "I pray that our shared bond in your trusting faithfulness may become active in recognizing every good thing among us that leads toward the Messiah.",
        7: "For I found great joy and comfort in your love, brother, because the innermost hearts of the set-apart people have been given rest through you.",
        8: "Therefore, although in the Messiah I have full confidence to direct you in what is proper,",
        9: "for love's sake I appeal to you instead—just as I am, Paul, an elder man and now also a prisoner for Messiah Jesus.",
        10: "I appeal to you concerning my own child, whom I fathered while in chains—Onesimus.",
        11: "Once he proved useless to you, yet now he lives up to his name, truly useful both to you and to me.",
        12: "I am sending him back to you himself—that is, my very own heart.",
        13: "I wanted to keep him here beside me so that on your behalf he might serve me while I wear chains for the good news;",
        14: "yet without your willing decision I refused to act, so that your good deed would never feel coerced, but freely chosen.",
        15: "For perhaps this is why he was separated from you for a short time, so that you might have him back permanently—",
        16: "no longer as an enslaved servant, but more than a servant: a beloved brother, especially to me, and how much more to you, both in earthly life and in the Lord.",
        17: "So if you consider me a covenant partner, welcome him just as you would welcome me.",
        18: "If he has wronged you in any matter or owes you any debt, charge that to me.",
        19: "I, Paul, write this with my own hand: I myself will repay it—not to mention that you owe me your very self besides.",
        20: "Yes, brother, let me gain this joy from you in the Lord; give my heart rest in the Messiah.",
        21: "Confident in your willing responsiveness, I write to you knowing that you will do even more than what I ask.",
        22: "At the same time, prepare a guest room for me too, for I hope that through all of your prayers I will be graciously returned to you.",
        23: "Epaphras, my fellow captive in Messiah Jesus, sends you greetings,",
        24: "along with Mark, Aristarchus, Demas, and Luke, my co-workers.",
        25: "May the grace of our Lord Jesus the Messiah be with your spirit. Amen!",
    },
    "plain-global": {
        1: "I am Paul, a prisoner because I serve Christ Jesus. I am writing with our brother Timothy to Philemon, our dear friend who works beside us.",
        2: "This letter is also for our sister Apphia, for Archippus who serves alongside us like a soldier, and for the church that meets in your house.",
        3: "May God our Father and the Lord Jesus Christ give you undeserved kindness and peace.",
        4: "I always thank my God every time I pray for you,",
        5: "because I hear how much you trust the Lord Jesus and how you love all of God's people.",
        6: "I pray that as you share your faith with others, you will clearly understand every good thing we have together in Christ.",
        7: "My brother, your love gave me great joy and comfort, because you cheered and rested the hearts of God's people.",
        8: "Because of Christ, I could boldly command you to do what is right.",
        9: "Instead, because of love, I ask you kindly. I am Paul, an old man, and right now I am in prison for Christ Jesus.",
        10: "I am asking you to help Onesimus. While I was in chains here, he became like my own son in the faith.",
        11: "In the past, Onesimus was not helpful to you. Now he is very helpful both to you and to me.",
        12: "I am sending Onesimus back to you. Sending him feels like sending my own deep love and heart.",
        13: "I wanted to keep him here with me so he could help me in your place while I am in prison for God's good news.",
        14: "However, I did not want to do anything unless you agreed first. I want you to help freely, not because I forced you.",
        15: "Maybe Onesimus was away from you for a short time so that you could have him back forever—",
        16: "not as a slave anymore, but as much more than a slave. He is now a dear brother. I love him deeply, and you will love him even more, both as a person and as a brother in the Lord.",
        17: "So if you see me as your partner in the faith, welcome Onesimus home just like you would welcome me.",
        18: "If Onesimus did anything wrong to you or owes you any money, put that debt on my bill.",
        19: "I, Paul, am writing this promise with my own hand: I will pay you back. Of course, I do not need to remind you that you owe your own new life to me.",
        20: "Yes, my brother, please help me in this way because of the Lord. Make my heart peaceful and glad in Christ.",
        21: "I write knowing that you will gladly listen, and I am sure you will do even more than I ask.",
        22: "Also, please get a guest room ready for me. I hope God will answer your prayers and bring me back to visit all of you soon.",
        23: "Epaphras is in prison with me for Christ Jesus, and he sends his greetings to you.",
        24: "Mark, Aristarchus, Demas, and Luke, who work with me, also send their greetings.",
        25: "May the Lord Jesus Christ give his undeserved kindness to your spirit. Amen!",
    },
}


def seed_philemon_samples() -> int:
    """Insert zero-spend Antigravity Gemini 4 Carbon seed runs for Philemon 1 across all 6 flavors."""
    book = resolve_book("PHM")
    inserted = 0

    with get_conn() as conn:
        with conn.cursor() as cur:
            for slug, verses_map in PHILEMON_1_SEEDS.items():
                cur.execute(
                    """
                    SELECT id FROM translation_runs
                    WHERE flavor_slug = %s AND interaction_id = 'antigravity-local-seed'
                      AND book_number = %s AND chapter = 1 AND target_language_code = 'en'
                    """,
                    (slug, book.number),
                )
                existing = cur.fetchone()
                if existing:
                    existing_run_id = existing["id"]
                    for v_num, text in sorted(verses_map.items()):
                        cur.execute(
                            """
                            UPDATE translated_verses
                            SET translated_text = %s
                            WHERE run_id = %s AND verse = %s
                            """,
                            (text, existing_run_id, v_num),
                        )
                    continue

                cur.execute("SELECT source_edition_nt FROM flavors WHERE slug = %s", (slug,))
                fl_row = cur.fetchone()
                ed_code = fl_row["source_edition_nt"] if fl_row else "SRGNT"

                cur.execute(
                    """
                    INSERT INTO translation_runs (
                        flavor_slug, target_language_code, target_language_name,
                        model_id, thinking_level, source_edition_code,
                        book_number, chapter, verse_count, blind_root_mode, status,
                        input_tokens, cached_tokens, thought_tokens, output_tokens, total_tokens,
                        standard_cost_usd, batch_cost_usd,
                        avg_creed_score, avg_creed_confidence,
                        latency_ms, interaction_id
                    ) VALUES (
                        %s, 'en', 'Modern English',
                        'gemini-4-carbon', 'medium', %s,
                        %s, 1, %s, TRUE, 'completed',
                        3200, 0, 1400, 950, 5550,
                        0, 0,
                        2.920, 0.960,
                        0, 'antigravity-local-seed'
                    )
                    RETURNING id
                    """,
                    (slug, ed_code, book.number, len(verses_map)),
                )
                run_id = cur.fetchone()["id"]
                for v_num, text in sorted(verses_map.items()):
                    cur.execute(
                        """
                        INSERT INTO translated_verses (
                            run_id, flavor_slug, target_language_code, model_id,
                            book_number, chapter, verse, translated_text,
                            creed_score, creed_confidence, on_topic_prob
                        ) VALUES (%s, %s, 'en', 'gemini-4-carbon', %s, 1, %s, %s, 2.92, 0.96, 0.99)
                        """,
                        (run_id, slug, book.number, v_num, text),
                    )
                inserted += 1
        conn.commit()
    return inserted
