# Changelog

## 0.3.1 — 2026-12-31

- **Mojo 1.3 compatibility**:
  - Updated `String.find()` / `String.rfind()` call sites for `Optional[Int]` returns (`.or_else(-1)`).
  - Replaced `InlineArray` with `Array` and `StringSlice` with `StringSpan`.
  - Fixed aliasing on `rendered = checkbox + rendered` in `render.mojo` and removed an unused `^` transfer in `block.mojo`.
  - Bumped `mojo` constraint to `>=1.3,<2` in `pixi.toml` and `recipe.yaml`.
  - All 137 unit tests, fuzz runner, benchmark build, and CommonMark conformance (`643/652`, 98.6%) pass with zero warnings.

## 0.3.0 — 2026-11-28

- **GitHub Flavored Markdown (GFM) extensions**:
  - Pipe tables (`B_TABLE`, `B_ROW`, `B_CELL`) with column alignment and cell count normalization.
  - Task-list checkboxes (`- [ ]`, `- [x]`, `- [X]`).
  - Strikethrough with matching one- or two-tilde delimiters.
  - Extended URL, email, `mailto:`, and `xmpp:` autolinks.
- **Additional opt-in extensions**:
  - Footnotes with unique repeated-reference ids and backlinks.
  - GitHub/Obsidian-style alert / callout blocks (`> [!NOTE]`, etc.).
  - GitHub-style heading slug generation and deduplication from displayed text.
- **MarkdownOptions** keeps every extension off by default to preserve
  CommonMark output. `MarkdownOptions.gfm()` enables the supported GFM syntax
  extensions; other extensions have independent flags.

## 0.2.0 — 2026-08-11

- **Builds on released Mojo 1.0.** The pixi channel moved from
  `max-nightly` to `max` and the dependency pin from `>=1.0.0b3.dev…` to
  `>=1.0,<2`; CI installs `mojo==1.0.0` from PyPI instead of the nightly
  index with `--prerelease allow`. The weekly drift check still runs
  against the latest nightly, so the repo still reports when the language
  moves under it. No source changes were needed.
- README test count corrected: 48 → 69. CommonMark conformance re-run
  on 1.0 and unchanged at 643/652 (98.6%).
- `pixi run fuzz` now passes `test/data/spec_cases.txt`. The task
  invoked the fuzz runner with no argument, so it aborted on
  `argv()[1]` — reproduced identically on the b3 nightly, so this is a
  pre-existing bug, not a 1.0 regression.

New `markdown.errors` module (exported from the package), adopting the
error-reporting pattern shared across the mojo-* parser suite:
`line_col(source, offset)` maps a byte offset to a 1-based (line, column)
pair — the column is the 1-based BYTE offset within the line, no UTF-8
decoding — and `parse_error(msg, source, offset)` builds an `Error` reading
`<msg> at line <L>, column <C>: '<snippet>'`, where the snippet is up to
~30 bytes of the offending line centered on the column,
whitespace-trimmed, with `...` where truncated, and never multi-line.

No parser call sites were wired: CommonMark treats every input as valid
markdown, so the parser has no input-error `raise` sites (the container
nesting cap degrades silently rather than raising). The module ships for
suite consistency and for downstream users who validate markdown-adjacent
input themselves.

## 0.1.0 — 2026-07-05

Initial release. CommonMark block parser (ATX/setext headings,
paragraphs, fenced and indented code blocks, blockquotes, ordered and
unordered lists, thematic breaks, HTML blocks, link reference
definitions) and inline parser (code spans, emphasis/strong, links,
images, reference links, autolinks, escapes, entities) with an HTML
renderer. 643 of 652 examples (98.6%) from the CommonMark 0.31.2 spec
test suite pass; the hand-written unit suite passes completely.

Robustness: fuzzing surfaced an unbounded-recursion stack overflow on
deeply nested containers, fixed with a 256-level nesting cap before release.
