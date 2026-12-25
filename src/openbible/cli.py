"""Command-line interface for OpenBible."""

from __future__ import annotations
import argparse
from pathlib import Path

import uvicorn
from rich.console import Console
from rich.table import Table

from .audit import audit_translated_book
from .canon import resolve_book
from .creeds import FLAVOR_CREEDS, generate_flavor_creed_via_api, seed_flavors_to_db
from .db import get_conn
from .export import export_flavor_data, format_as_json, format_as_txt, format_as_usfm
from .ingest import import_private_reference, run_full_ingestion
from .pipeline import (
    ALL_ARENA_MODELS,
    ARENA_MODELS,
    run_arena_passage_matrix,
    translate_book,
    translate_books_parallel,
    translate_chapter,
)
from .seed_samples import seed_philemon_samples
from .site_builder import build_public_site_data
from .versification import apply_and_catalog_versification

console = Console()


def cmd_ingest(_args: argparse.Namespace) -> None:
    run_full_ingestion()
    n_fl = seed_flavors_to_db()
    n_sm = seed_philemon_samples()
    console.print(f"[green]Seeded {n_fl} Flavor Creeds and {n_sm} starter Philemon runs.[/green]")


def cmd_seed(_args: argparse.Namespace) -> None:
    n_fl = seed_flavors_to_db()
    n_sm = seed_philemon_samples()
    console.print(f"[green]Upserted {n_fl} Flavor Creeds and {n_sm} Philemon runs.[/green]")


def cmd_translate(args: argparse.Namespace) -> None:
    flavors = [f["slug"] for f in FLAVOR_CREEDS] if args.flavors == "all" else [x.strip() for x in args.flavors.split(",")]
    models = [x.strip() for x in args.models.split(",")]
    book = resolve_book(args.book)

    table = Table(title=f"Gemini Blind Root-Text Run — {book.name} {args.chapter} ({args.lang_name})")
    for col in ("Flavor", "Model", "Think", "Verses", "In Tok", "Thought", "Out Tok", "Std USD", "Batch USD", "Creed"):
        table.add_column(col, justify="right" if col in ("Verses", "In Tok", "Thought", "Out Tok", "Std USD", "Batch USD", "Creed") else "left")

    for m in models:
        for fl in flavors:
            console.print(f"[cyan]Translating[/cyan] {book.code} {args.chapter} · [bold]{fl}[/bold] via [bold]{m}[/bold]...")
            res = translate_chapter(
                book_id=book.code,
                chapter=args.chapter,
                flavor_slug=fl,
                model_id=m,
                thinking_level=args.thinking,
                target_language_code=args.lang,
                target_language_name=args.lang_name,
                evaluate_decisions=args.evaluate,
            )
            table.add_row(
                res["flavor"],
                res["model"],
                res["thinking_level"],
                str(res["verses"]),
                f"{res['input_tokens']:,}",
                f"{res['thought_tokens']:,}",
                f"{res['output_tokens']:,}",
                f"${res['standard_cost_usd']:.5f}",
                f"${res['batch_cost_usd']:.5f}",
                f"{res['avg_creed_score']:.2f}/3" if res["avg_creed_score"] is not None else "—",
            )
    console.print(table)


def cmd_cost(_args: argparse.Namespace) -> None:
    from .server import get_cost_telemetry

    data = get_cost_telemetry()
    table = Table(title="Gemini 4 Model Cost Telemetry & Full NT / OT / 6-Flavor Bible Projections")
    for col in ("Model", "Std Rate (1M)", "Tested Verses", "Actual Spend", "1x NT (Std)", "1x NT (Batch)", "1x OT (Batch)", "6 Full Bibles (Batch)"):
        table.add_column(col, justify="left" if col == "Model" else "right")

    for p in data["projections"]:
        table.add_row(
            p["model_id"],
            f"${float(p['input_per_1m_usd']):.2f} / ${float(p['output_per_1m_usd']):.2f}",
            str(p["verses_translated"]),
            f"${float(p['actual_spend_usd']):.4f}",
            f"${float(p['projected_1_nt_standard_usd']):.2f}",
            f"${float(p['projected_1_nt_batch_usd']):.2f}",
            f"${float(p['projected_1_ot_batch_usd']):.2f}",
            f"${float(p['projected_6_flavors_full_bible_batch_usd']):.2f}",
        )
    console.print(table)


def cmd_import_ref(args: argparse.Namespace) -> None:
    count = import_private_reference(
        code=args.code,
        name=args.name,
        file_path=Path(args.file),
        language=args.lang,
    )
    console.print(f"[green]Imported {count:,} private comparison verses under code '{args.code.upper()}'.[/green]")


def cmd_export(args: argparse.Namespace) -> None:
    book_num = resolve_book(args.book).number if args.book else None
    payload = export_flavor_data(
        args.flavor,
        target_language_code=args.lang,
        model_id=args.model,
        book_number=book_num,
    )
    if args.format == "usfm":
        out = format_as_usfm(payload)
    elif args.format == "json":
        out = format_as_json(payload)
    else:
        out = format_as_txt(payload)

    if args.out:
        dest = Path(args.out)
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text(out, encoding="utf-8")
        console.print(f"[green]Exported {len(payload['verses'])} verses to {dest}[/green]")
    else:
        print(out)


def cmd_create_creed(args: argparse.Namespace) -> None:
    creed = generate_flavor_creed_via_api(
        slug=args.slug,
        brief=args.brief,
        source_nt=args.nt_source,
        model_id=args.model,
    )
    console.print_json(data=creed)


def cmd_serve(args: argparse.Namespace) -> None:
    console.print(f"[green bold]AIB Reader:[/green bold] http://{args.host}:{args.port}")
    console.print(f"[green bold]AIB Model Shootout Lab:[/green bold] http://{args.host}:{args.port}/arena")
    uvicorn.run("openbible.server:app", host=args.host, port=args.port, reload=False)


def cmd_arena(args: argparse.Namespace) -> None:
    if args.models == "all":
        models = ALL_ARENA_MODELS
    elif args.models in ("winner", "active"):
        models = ARENA_MODELS
    else:
        models = [m.strip() for m in args.models.split(",")]
    flavors = None if args.flavors == "all" else [f.strip() for f in args.flavors.split(",")]
    passages = [p.strip() for p in args.passages.split(",")]

    for p_slug in passages:
        console.print(f"[cyan bold]Running Arena shootout for passage:[/cyan bold] {p_slug}...")
        runs = run_arena_passage_matrix(
            passage_slug=p_slug,
            models=models,
            flavors=flavors,
            thinking_level=args.thinking,
            evaluate_decisions=args.evaluate,
            force=args.force,
            max_workers=args.workers,
        )
        total_std = sum(r["standard_cost_usd"] + r["decision_cost_usd"] for r in runs)
        console.print(f"[green]Completed {len(runs)} runs for {p_slug} (Std cost: ${total_std:.4f})[/green]")


def cmd_translate_book(args: argparse.Namespace) -> None:
    flavors = [f["slug"] for f in FLAVOR_CREEDS] if args.flavors == "all" else [f.strip() for f in args.flavors.split(",")]
    books = [resolve_book(b.strip()) for b in args.book.split(",") if b.strip()]
    if len(books) > 1:
        b_codes = [b.code for b in books]
        console.print(
            f"[cyan bold]Translating {len(books)} books in shared parallel pool ({', '.join(b_codes)})[/cyan bold] "
            f"flavors={flavors} on [bold]{args.model}[/bold] (tier=[bold]{args.tier}[/bold], evaluate=[bold]{args.evaluate}[/bold], workers={args.workers})..."
        )
        runs = translate_books_parallel(
            book_ids=b_codes,
            flavors=flavors,
            model_id=args.model,
            thinking_level=args.thinking,
            service_tier=args.tier,
            target_language_code=args.lang,
            target_language_name=args.lang_name,
            evaluate_decisions=args.evaluate,
            force=args.force,
            max_workers=args.workers,
        )
        billed = sum(r["billed_cost_usd"] for r in runs)
        std_eq = sum(r["standard_cost_usd"] + r["decision_cost_usd"] for r in runs)
        verses = sum(r["verses"] for r in runs)
        console.print(
            f"[green bold]Completed {len(runs)} chapter runs across {', '.join(b_codes)} ({verses:,} verses)[/green bold] · "
            f"Billed ({args.tier}): [bold]${billed:.4f}[/bold] (Standard equiv: ${std_eq:.4f})"
        )
        return

    for book in books:
        console.print(
            f"[cyan bold]Translating full book {book.name} ({book.code})[/cyan bold] "
            f"flavors={flavors} on [bold]{args.model}[/bold] (tier=[bold]{args.tier}[/bold], evaluate=[bold]{args.evaluate}[/bold], workers={args.workers})..."
        )
        runs = translate_book(
            book_id=book.code,
            flavors=flavors,
            model_id=args.model,
            thinking_level=args.thinking,
            service_tier=args.tier,
            target_language_code=args.lang,
            target_language_name=args.lang_name,
            evaluate_decisions=args.evaluate,
            force=args.force,
            max_workers=args.workers,
        )
        billed = sum(r["billed_cost_usd"] for r in runs)
        std_eq = sum(r["standard_cost_usd"] + r["decision_cost_usd"] for r in runs)
        verses = sum(r["verses"] for r in runs)
        console.print(
            f"[green bold]{book.code}: Completed {len(runs)} chapter runs ({verses:,} verses)[/green bold] · "
            f"Billed ({args.tier}): [bold]${billed:.4f}[/bold] (Standard equiv: ${std_eq:.4f})"
        )


def cmd_audit(args: argparse.Namespace) -> None:
    report = audit_translated_book(
        args.book,
        model_id=args.model,
        lang=args.lang,
        mark_status=args.status,
        agent_notes=args.notes,
        axioms_adjusted=args.axioms,
    )
    console.print(
        f"[bold]Audit for {report['book_name']} ({report['book']}) [{report['model']}]:[/bold] "
        f"{report['issue_count']} finding(s)"
    )
    for f in report["findings"]:
        color = "red" if f["severity"] == "ERROR" else "yellow"
        ref = f.get("ref", report["book"])
        console.print(f"  [{color}]{f['severity']}[/{color}] [{f['flavor']}] {ref} ({f['check']}): {f['detail']}")


def cmd_versify(_args: argparse.Namespace) -> None:
    summary = apply_and_catalog_versification()
    console.print(f"[green bold]Versification catalog & NT boundary alignment complete:[/green bold] {summary}")


def cmd_build_site(_args: argparse.Namespace) -> None:
    summary = build_public_site_data()
    console.print(f"[green bold]Built public CC0 site bundle & downloads:[/green bold] {summary}")


def main() -> None:
    parser = argparse.ArgumentParser(prog="openbible", description="OpenBible multi-flavor AI translation pipeline")
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("ingest", help="Download & bulk-load all Greek/Hebrew manuscripts + reference Bibles into PostgreSQL").set_defaults(func=cmd_ingest)
    sub.add_parser("seed", help="Upsert the 6 Flavor Creeds and Philemon starter translations").set_defaults(func=cmd_seed)

    p_tr = sub.add_parser("translate", help="Run blind root-text Gemini translation on a chapter")
    p_tr.add_argument("--book", required=True, help="Book code, e.g. PHM, PHP, JHN, GEN")
    p_tr.add_argument("--chapter", type=int, required=True)
    p_tr.add_argument("--flavors", default="clear-modern", help="Flavor slug(s), default 'clear-modern' (AIBM), or 'all'")
    p_tr.add_argument("--models", default="gemini-4-carbon", help="Comma-separated models (default: gemini-4-carbon)")
    p_tr.add_argument("--thinking", default=None, help="minimal | low | medium | high | xhigh")
    p_tr.add_argument("--lang", default="en", help="Target language code, e.g. en, es, sw, tl")
    p_tr.add_argument("--lang-name", default="Modern English", help="Target language human name, e.g. 'Modern Spanish'")
    p_tr.add_argument("--evaluate", action=argparse.BooleanOptionalAction, default=True, help="Score verses via Gemini Decision 2")
    p_tr.set_defaults(func=cmd_translate)

    sub.add_parser("cost", help="Display Gemini token spend and NT/OT/6-Flavor Bible cost projections").set_defaults(func=cmd_cost)

    p_im = sub.add_parser("import-ref", help="Import a local private comparison Bible file (CSV or TSV)")
    p_im.add_argument("--code", required=True, help="Short code, e.g. MY_ESV")
    p_im.add_argument("--name", required=True, help="Display name")
    p_im.add_argument("--file", required=True, help="Path to CSV or TSV file")
    p_im.add_argument("--lang", default="en")
    p_im.set_defaults(func=cmd_import_ref)

    p_ex = sub.add_parser("export", help="Export CC0 translated scripture to TXT, USFM 3.0, or JSON")
    p_ex.add_argument("--flavor", required=True, help="Flavor slug, e.g. clear-modern")
    p_ex.add_argument("--format", choices=["txt", "usfm", "json"], default="txt")
    p_ex.add_argument("--lang", default="en")
    p_ex.add_argument("--book", default=None)
    p_ex.add_argument("--model", default=None, help="Optional model_id filter, e.g. gemini-4-carbon")
    p_ex.add_argument("--out", default=None)
    p_ex.set_defaults(func=cmd_export)

    p_cr = sub.add_parser("create-creed", help="Have Gemini 4 Carbon author a new Flavor Creed via API")
    p_cr.add_argument("--slug", required=True)
    p_cr.add_argument("--brief", required=True)
    p_cr.add_argument("--nt-source", default="SRGNT", choices=["SRGNT", "BYZ_RP", "MACULA_GREEK"])
    p_cr.add_argument("--model", default="gemini-4-carbon")
    p_cr.set_defaults(func=cmd_create_creed)

    p_sv = sub.add_parser("serve", help="Start the local Side-by-Side Reader & Cost Telemetry web bench")
    p_sv.add_argument("--host", default="127.0.0.1")
    p_sv.add_argument("--port", type=int, default=8420)
    p_sv.set_defaults(func=cmd_serve)

    p_ar = sub.add_parser("arena", help="Run 4-model × 6-flavor shootout on famous benchmark passages")
    p_ar.add_argument("--passages", default="jhn-1-1-5", help="Comma-separated passage slugs")
    p_ar.add_argument("--models", default="all", help="'all' (Carbon,Neon,Helium,Flash-Lite) or comma-separated")
    p_ar.add_argument("--flavors", default="all", help="'all' or comma-separated flavor slugs")
    p_ar.add_argument("--thinking", default="medium")
    p_ar.add_argument("--workers", type=int, default=6)
    p_ar.add_argument("--force", action="store_true")
    p_ar.add_argument("--evaluate", action=argparse.BooleanOptionalAction, default=True)
    p_ar.set_defaults(func=cmd_arena)

    p_tb = sub.add_parser("translate-book", help="Translate 1 or comma-separated books (defaults to AIBM 'clear-modern' on 50%-off flex tier + Decision 2)")
    p_tb.add_argument("--book", required=True, help="Book code(s), e.g. MRK,JHN,MAT,LUK")
    p_tb.add_argument("--flavors", default="clear-modern", help="Default 'clear-modern' (AIBM) or 'all'")
    p_tb.add_argument("--model", default="gemini-4-carbon")
    p_tb.add_argument("--thinking", default="medium")
    p_tb.add_argument("--tier", default="flex", choices=["flex", "standard"], help="50%-discounted flex tier or standard")
    p_tb.add_argument("--workers", type=int, default=8)
    p_tb.add_argument("--lang", default="en")
    p_tb.add_argument("--lang-name", default="Modern English")
    p_tb.add_argument("--force", action="store_true")
    p_tb.add_argument("--evaluate", action=argparse.BooleanOptionalAction, default=True)
    p_tb.set_defaults(func=cmd_translate_book)

    p_au = sub.add_parser("audit", help="Run automated gotcha & compliance audit on a translated book")
    p_au.add_argument("--book", required=True, help="Book code, e.g. GAL, ROM")
    p_au.add_argument("--model", default="gemini-4-carbon")
    p_au.add_argument("--lang", default="en")
    p_au.add_argument("--status", default=None, choices=["auto_checked", "agent_reviewed", "human_approved", "needs_fix"])
    p_au.add_argument("--notes", default=None)
    p_au.add_argument("--axioms", default=None)
    p_au.set_defaults(func=cmd_audit)

    sub.add_parser("versify", help="Catalog all 66-book versification shifts and align NT verse splits to English").set_defaults(func=cmd_versify)
    sub.add_parser("build-site", help="Generate CC0 static JSON & TXT/USFM/JSON downloads for web/ (aib.jippylong12.xyz)").set_defaults(func=cmd_build_site)

    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
