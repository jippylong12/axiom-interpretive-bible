# Private Local Reference Bibles (`data/private_refs/`)

Everything inside `data/private_refs/` (except this README) is `.gitignore`d so you can load personal licensed Bibles on your own machine for private side-by-side comparison without ever committing or redistributing copyrighted text.

## Supported Import Formats

1. **CSV** (`Book,Chapter,Verse,Text`)
2. **TSV** (`Genesis 1:1<TAB>In the beginning...` or `Book<TAB>Chapter<TAB>Verse<TAB>Text`)

## Import Command

```bash
uv run openbible import-ref \
  --code MY_REF \
  --name "Personal Comparison Version" \
  --file data/private_refs/my_version.tsv
```

Imported versions are flagged `is_private = TRUE` in `openbible_local` so public export commands (`openbible export`) never include them.
