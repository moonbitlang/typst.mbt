# PPTX probes

One Typst document per feature area of the PPTX export. CI exports each with
the CLI and validates the deck against the Office 2021 schemas of the Open
XML SDK, with no baseline of accepted errors
(`scripts/ci/pptx_validate.sh`, which needs .NET 8). `validator/` is that
validator. The `pptx` stage of `tests/runner` checks the export's content on
the whole paged corpus; these probes check the package against the schema.

## Fidelity in PowerPoint (`fidelity/`, macOS, opt-in)

`fidelity/*.typ` are small documents for what PowerPoint does with the deck
that no schema or content check can see: where it puts lines, equations and
table rows (`docs/pptx-export-plan.md` §6.6). Each page holds one thing, so
a difference points at it.

| Fixture | Pages |
| --- | --- |
| `spacing.typ` | 1–7: Aptos, Calibri, Cambria, Times New Roman, Arial, Consolas and Verdana at 12, 24 and 48pt, two lines each (exact spacing); 8: leading 1em and 1.5em; 9: a paragraph PowerPoint wraps again; 10: paragraphs with inline scripts (relative spacing); 11: with inline fractions |
| `equations.typ` | display and inline fractions; scripts and limits; matrices and vectors, inline too; cases; braces with labels; numbered and aligned equations |
| `tables.typ` | merged cells with all borders; partial borders (`stroke` by cell, `hline`) around a 2×2 merge; rows of 10 to 24pt text |
| `terms.typ` | a term list; `h()` gaps (absolute, `em`, `fr`); links to URLs and to a label; the label's page |

The fixtures name Office fonts, which CI doesn't have, so they stay out of
`pptx_validate.sh` (an unknown font is a warning there).

### Running it

```sh
scripts/pptx_powerpoint.sh                 # all fixtures; about 10 seconds
scripts/pptx_powerpoint.sh tests/pptx/fidelity/tables.typ
scripts/pptx_powerpoint.sh --update        # rewrite fidelity/results.txt
```

It needs macOS, Microsoft PowerPoint (measured with 16.115) and `swiftc`
(the Xcode command line tools). It opens the decks from the checkout's
`target/`: decks outside the checkout, in the system's temporary folder
for example, may not open. For each fixture it does this:

1. Export a PDF and a deck with the release CLI. Both use PowerPoint's own
   fonts (`--ignore-system-fonts --font-path "<PowerPoint.app>/Contents/Resources/DFonts"`),
   so both sides set the same faces.
2. Open the deck in PowerPoint and copy each slide to the clipboard
   (`copy object slide k of presentation "<name>"`). The slide is on the
   clipboard as PDF, and `ppttool clip` saves it. PowerPoint's scripted
   "save as PDF" hangs in the sandbox, so the harness doesn't use it.
   Presentations are addressed by name (`pptx-fidelity-<fixture>.pptx`),
   never as the active one. The clipboard is emptied before each copy,
   so a copy that fails stops the run instead of saving the slide before.
   The clipboard's items are saved first and put back at the end.
3. Compare each page with its slide (`ppttool compare`). Both are drawn at
   8 pixels per point. A *band* is a run of rows holding ink (darker than
   mid grey): a line of text, an equation, a rule. Gaps under 0.5pt join.
   Vertical rules (at most 1.5pt wide and 15pt tall) are left out, or a
   table's column borders would join all its rows into one band. So are
   glyphs that thin and tall, such as a 20pt `|`, on both sides alike:
   their line is measured by its other ink. The
   bands of the two sides are aligned in order (a band can be missing on
   either side), and each pair is compared:
   - its top and bottom, against `--tol` (1pt);
   - its leftmost and rightmost ink, against `--xtol` (2pt).

   A page passes when every band is matched within both tolerances.

The output goes to `target/pptx-powerpoint/<fixture>/`:
- `report.txt` lists every page's bands, with offsets over a tolerance
  marked `!`;
- `side-by-side.png` shows Typst (left) and PowerPoint (right) per page;
- `typst.pdf`, `slide-N.pdf` and the deck are kept for a closer look.

`target/pptx-powerpoint/ppttool` also prints a PDF's bands (`bands`, with
an optional x range) and a font's metrics as CoreText and its tables give
them (`fontmetrics`), the measurements behind §3.2 of the plan.

`fidelity/results.txt` is the reference: one line per page. A run exits 1
on a regression against it:
- a page that passed now differs;
- a page that differed differs more: its worst offset grew by more than
  the tolerance, or more bands are unmatched;
- a page that differed has no slide, or a slide of another size, where it
  had neither before;
- a page is missing, or is not in the reference (an extra slide, or a
  fixture that grew a page or is new).

A page that starts to pass is reported as an improvement. Run with
`--update` after an intended change and commit the new reference with it.
The harness is not in CI: it needs PowerPoint and a logged-in user.

### Results (PowerPoint 16.115, macOS)

9 of 24 pages pass. The rest differ in these ways:

- **Exact spacing** (`spacing` 1–8) mostly lands within 1pt, as measured
  by hand for §3.2: Aptos, Calibri, Times New Roman and Consolas pass,
  and so do the wider leadings (p8). These are just over:
  - Cambria (p3): the 48pt lines are 1.0 to 1.2pt high.
  - Arial (p5): the first 24pt line is 1.1pt low.
  - Verdana (p7): the 24pt lines are 1.6 and 2.0pt low.

  Of these fonts §3.2 measured only Arial, at 12, 24 and 48pt within
  0.6pt, so the quarter-line descent may not hold for every face.
- **Wrapping** (`spacing` p9): PowerPoint breaks the 8-line paragraph
  where Typst does, and every line is within 0.9pt.
- **Relative spacing** (`spacing` p10): lines with inline scripts in Times
  New Roman (20pt) and Verdana (14pt) are 0.6 to 2.1pt low, growing line by
  line. Aptos (16pt) is within 0.2pt.
- **Inline fractions** (`spacing` p11): by design (§3.2), a line with an
  equation taller than the line grows in PowerPoint, where Typst lets the
  fraction into the leading. The first line is 4.5pt low, the second 6.9pt,
  and what follows moves down with them.
- **Display equations** (`equations`, all pages). PowerPoint sets math to
  heights of its own:
  - Even a display equation of the same height as Typst's is 3 to 4pt
    lower, e.g. the cases on p4.
  - A nested fraction is not shrunk, so p1's equation is taller.
  - Matrix delimiters hug their entries, and columns are spaced wider:
    `cGp`/`cSp` are ignored, a known limit (p3).
  - Inline matrices and cases are not shrunk, a known limit (p3).
  - Brace labels sit further from the brace (p5, 6 to 15pt).
  - The text line above each equation (Calibri 20pt) is 0.9pt low on every
    page: within tolerance, but steady.
- **Tables** (`tables`): rules are exact. Cell text is 0.4 to 1.0pt low
  (p1 and p2 pass at 1.0 and 0.6pt). On p3 the rows drift to 0.8pt, and the
  24pt row's descent reaches 1.9pt lower.
- **Term lists and gaps** (`terms` p1, p2). Lines of Aptos 18pt are pitched
  about 0.5pt wider than Typst's, so they drift 0.4 to 1.8pt by the fourth
  line.
- **`h(1fr)` at the start of a line** (`terms` p2): the first run found
  `#h(1fr) pushed right` after a `\` line break at the left margin, 300pt
  off. The gap is now a no-break space as wide as it (§3.4), and the line
  is within 0.2pt.
- **Links** (`terms` p3): PowerPoint draws hyperlinks underlined in the
  theme's hyperlink colour, a known limit (§3.4). The underline of the
  wrapped URL is an extra band, and the lines drift as on p1.

PowerPoint doesn't hyphenate, a known limit (§3.2). The fixtures leave
hyphenation off (no justified text), so it doesn't show here.
