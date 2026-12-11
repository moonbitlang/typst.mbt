# PPTX export backend: plan

Status: revision 5; phase 0 released as `pptx@0.2.0`.

- Revision 3 rewrote the plan for native, editable output.
- Revision 4 adds the verified findings of a second Gemini 4 Neon (High)
  review through `agy`, and records what phase 0 delivered in office.mbt.
- Revision 5 fixes the delivery order (MVP first) and the foundation rules
  in §0.1.

## 0. Goal and principles

The exported deck should look like a person built it in PowerPoint:

- Text sits in real text boxes and placeholders as paragraphs that wrap.
- Slide titles go in the title placeholder.
- Lists use real bullets and numbering with indent levels.
- Tables are real tables.
- Shapes are preset shapes where possible.
- Equations are PowerPoint equations.
- Links are hyperlinks on text runs.
- Speaker notes are notes.

Rules:

1. **No rasterising or outlining as a fallback.** The only pictures are images
   the author put in the document (`image(...)`). If something has no native
   equivalent (clipping, tiling, conic gradients, skew), use the closest
   native construct and emit a warning. Never draw it as a picture.
2. **Structure first, then position.** Recover the document's structure from
   the frames plus their introspection `Tag`s. Use the laid-out frames only to
   place and size what PowerPoint draws.
3. **Editability beats pixel fidelity.** PowerPoint re-wraps and re-shapes the
   text. We use the same fonts, sizes and line spacing so the result stays
   close, but exact glyph positions are not a goal.

### 0.1 Delivery: MVP first, on a foundation sized for the full scope

Ship the MVP (phases 1–6 and the core of V) first. Build its foundation so
that phases 7–9 only add code and do not reshape what is already there:

1. **Three stages with plain data between them.**
   - `walk`: frames and tags → block tree.
   - `plan`: block tree → slide model (placeholders, boxes, positions, ids).
   - `emit`: slide model → office.mbt calls.

   The block tree and slide model are our own types, with no office.mbt types
   in them. Changes to the office.mbt API then touch only `emit`. Each stage
   has its own snapshot tests.
2. **A complete block vocabulary from day one.** The walker recognises every
   block kind in §3: `Table`, `Equation`, `Code` and subslides included.
   Until a later phase adds a dedicated emitter, `plan` degrades the block to
   native, editable content and emits a spanned warning:
   - a table becomes positioned text boxes;
   - an equation becomes a text run of its source text;
   - code becomes a monospace text box.

   A later phase then replaces that degradation without touching `walk`.
3. **Options are non-breaking to extend.** `PptxOptions` is a `pub` struct
   (not `pub(all)`) built by `PptxOptions::new(...)` with labelled optional
   arguments. Later options (`merge_subslides`, font-weight policy) add
   arguments, so existing callers keep compiling.
4. **Every degradation is a spanned warning.** `strict` turns warnings into
   errors, so a user can find out exactly what is not native.
5. **Deterministic output.** Shape ids, names, media part names and
   relationship ids depend only on the document, so the same input gives the
   same bytes. That makes golden tests and caching possible.
6. **Verification grows with the code.** The block-tree snapshots, the
   content oracle (§6.3) and the schema gate (§6.5) start in phase 1 and grow
   with every phase. They are not a separate phase at the end.

## 1. Difficulty

| Scope | Effort (engineer-days) | Difficulty |
| --- | --- | --- |
| **MVP:** structure walker, text boxes and paragraphs, titles, lists, shapes, author images, links, metadata, core verification | 25–36 | High |
| **Full:** MVP plus tables, equations (OMML), code blocks, notes, sections, subslide merging, full verification | 53–81 | Very high |

Revision 3 estimated 15–20 and 35–55 days. The review found those 35–50%
too low, for these reasons:

- **Tags cover less than assumed (§3.1).**
  - Shapes and containers emit no tags.
  - List items are marked by PDF marker tags, not item tags.
  - `ParElem` is missing in single-paragraph containers.
  - Tags carry no style chain.
- **Floats, footnotes and broken table cells.** Their content sits away from
  their tags, under `FrameParent`. Tags also nest out of order.
- **Text-box geometry (§3.2).** Paragraph width can't be read from frames, and
  PowerPoint places the first line differently from Typst.
- **Equations (§3.4).** They need a direct Typst-math-to-OMML converter,
  because the HTML backend's MathML can't be reused.
- **Touying (§3.3).** Titles are hidden headings with the visible title in
  the page header, and `#pause` often splits a paragraph.

Phase 0 (office.mbt) took about the estimated time and is done apart from the
release (§2.1).

## 2. Dependency and upstream work

Depend on `moonbitlang/pptx` (it pulls in `moonbitlang/ooxml` and
`Milky2018/xml`). The dependency graph doesn't overlap ours, and the library
packages build for wasm. Run `scripts/ci/package_smoke.sh` on native and wasm
as soon as the dependency is added. `ooxml/opc` uses the experimental
`core/archive/zip`.

### 2.1 Phase 0: office.mbt changes, to be released as `pptx@0.2.0`

The work is on office.mbt branch `claude/pptx-editable-export-apis`, with a
CHANGELOG entry. It includes API breaks, so the release is the minor version
0.2.0, not 0.1.6. pagelayout and office-lib already build against the
changes.

| Need | API now available |
| --- | --- |
| Text-box insets, wrap, anchor, autofit, rotation, vertical text | `BodyProperties::with_insets`/`with_wrap`/`with_anchor`/`with_auto_fit`/`with_rotation`/`with_vertical_text`, `TextBody::with_body_properties` |
| Text boxes that PowerPoint treats as text boxes | `AutoShape::textbox` writes `txBox="1"`; `AutoShape::is_text_box` |
| Translucent colours | `Color::with_alpha`, `Color::with_transform` |
| Radial gradients | `PathRect`/`PathCircle`/`PathShape` with `FillRect?` (`a:fillToRect`) |
| Dashed strokes | `DashStyle::DashCustom(Array[DashStop])` (`a:custDash`) |
| Bullets that look hand-made | `ParagraphProperties.bullet_color`/`bullet_size`/`bullet_font` (`TextFont`), written in schema order |
| Equations | `ParagraphContent::MathContent(MathZone)`: OMML in `a14:m` inside `mc:AlternateContent`, with fallback runs; `Shape::math_choice` reads them back |
| Images without O(K·M) cost | `Presentation::embed_image_mut`/`embed_svg_image_mut`: de-duplicated media and relationships; the caller adds the `Picture` |
| Document fonts as theme fonts | `Presentation::set_theme_fonts_mut`, `FontCollection::of_typefaces` |
| Shared page background | `Presentation::set_master_background_mut`/`master_background` |
| Notes | `Presentation::set_notes_paragraphs_mut`; `set_notes_mut` writes one paragraph per line |
| Verification of links | `Presentation::hyperlink_target`, `Shape::click_rid`; table-cell links are now resolved |

Fixes found on the way:

- Theme round trips wrote `a:fmtScheme` outside `a:themeElements`, which made
  PowerPoint offer a repair.
- Replayed XML rebound `mc`/`a14`/`p14` as `extN`, which broke
  `mc:Choice Requires`.
- `mc:AlternateContent` shapes moved out of the shape tree on re-write.

Each fix has a regression test. A demo deck that uses every new API passes
the OpenXML SDK validator (`pptx/sdk_validity`).

Not done, and not needed for the MVP:

- **Forward slide links.** `update_slide_mut` resolves a slide link only if
  the target slide exists. The exporter creates all slides first (§3.5).
- **`notes_slides()` order.** It returns notes in package order, not slide
  order. Verification maps notes through the slide relationships.
- **Missing setters.** `TableCellProperties` has no `anchor_ctr`,
  `vertical_text` or diagonal-border setters.
- **Placeholder geometry.** `TitleOnly`/`TitleSlide` layouts use 4:3
  placeholder geometry. The exporter positions title placeholders itself.
- **Fonts.** Font embedding is unsupported, so decks rely on fonts installed
  where they are opened.

## 3. Architecture

```
pptx/
  lib.mbt          pub fn pptx(document, options) -> Warned[Result[Bytes, Array[SourceDiagnostic]]]
  walk.mbt         frame + Tag walker -> per-page block tree (§3.1)
  blocks.mbt       Block types: Title, Par, List, Table, Figure/Image, Equation, Code, Shape, Artifact
  geom.mbt         classify untagged shapes: rect, roundRect + adjust, ellipse, line, other
  text.mbt         Par/runs -> TextBody (paragraph and run properties)
  title.mbt        heading / touying title -> title placeholder
  list.mbt         list/enum/terms -> bullets / autonum / levels
  table.mbt        table/grid -> a:tbl
  shape.mbt        classified shapes -> prstGeom or custGeom, text-in-shape
  paint.mbt        Paint/Stroke -> fill/ln (sRGB via to_rgb, gradient stop bisection)
  image.mbt        author images -> Picture (SVG + PNG fallback, Webp/Pixel -> PNG)
  math.mbt         equation -> OMML (§3.4)
  link.mbt         Url / Position / Location -> run or shape hyperlink, page remap
  present.mbt      speaker notes, subslides -> animations, sections
  assemble.mbt     slide creation, shape ids, media dedup, link resolution
```

### 3.1 Recovering structure

Walk each page's frames in order and keep the open elements from
`Tag::Start`/`Tag::End`, along with the transform and the enclosing frame.
Put each frame item into the innermost block that collects it.

The tags don't cover everything, so the walker needs more than a stack:

- **Shapes and containers emit no tags.**
  - `rect`, `ellipse`, `circle`, `line`, `polygon`, `curve`, `box`, `block`,
    `align`, `pad`, `stack` and `columns` have no tag capability.
  - Rounded rects, ellipses and polygons all become `Geometry::Curve`. So do
    table borders, underlines and fraction bars.
  - `geom.mbt` therefore classifies shapes from their geometry:
    - a rectangle;
    - a rounded rectangle, with its radius giving `avLst`;
    - an ellipse (four cubic arcs with the kappa ratio);
    - a line;
    - anything else becomes `custGeom`.
  - A filled or stroked shape that encloses exactly one text block becomes a
    shape with a text body. That match uses bboxes, not tags.
- **List items.** `list_like_grouping` detaches the item tags. Item
  boundaries come from the `PdfMarkerTag` `ListItemLabel`/`ListItemBody`
  (and `TermsItemLabel`/`TermsItemBody`) markers. Nesting depth comes from
  how the markers nest.
- **Paragraphs.** `ParElem` is left out in headings, tight list items,
  single-paragraph cells and single-paragraph boxes. Text inside a block tag
  with no `Par` still forms a paragraph.
- **No styles in tags.** Tags carry the element's own fields only: no list
  depth, alignment, direction, spacing or resolved lengths. Read those from
  the frames (x offsets, line positions) instead.
- **Tables.** `table.header`/`table.footer` emit no tags. Use the
  synthesised `CellGrid` on the table tag for spans, fills, strokes and
  header rows. Drop repeated header and footer cells (`is_repeated`). Place
  rowspan cells by grid position, not frame order.
- **Out-of-order tags.** `Start A, Start B, End A, End B` happens with
  paragraph breaks inside styled spans and with regex show rules. Close tags
  by location, not by popping the stack.
- **Detached content.** Floats, footnote entries and page-broken cells put
  their content in `GroupItem`s with a `FrameParent` elsewhere on the page,
  or on a later page. Attach it to its parent by location. Broken cells
  suspend and resume their open tags (see `unfinished_stacks` in
  `pdf/tags_build.mbt`).
- **Artifacts.** Header, footer and background are wrapped in
  `ArtifactElem`, but `page.foreground` is not. Detect it by its place in the
  page frame.

`pdf/tags_build.mbt`, `tags_groups.mbt` and `tags_table.mbt` already solve
the last four points. Measure first: if their first pass can be called
without PDF-specific state, reuse it (saving about 5–8 days). Otherwise copy
its approach and keep PDF untouched.

### 3.2 Text boxes

- **One text box per top-level text block** (a paragraph group in one
  container), not one per line or per item.
- **Width.** Layout puts each line in its own soft frame, and small frames are
  inlined into their parent, so the frames don't give the paragraph width.
  - Take the width from the enclosing hard frame, table cell or column.
  - `place`, `block(width: auto)`, `box(width: auto)` and `page(width: auto)`
    shrink to the widest line. Detect that and add horizontal slack so
    PowerPoint doesn't wrap early.
- **Box settings.** Wrap is `square`, insets are 0, autofit is `none`, anchor
  is `top`, and the shape is a text box (`txBox="1"`).
- **Line spacing.**
  - Set `lnSpc` in exact points from the measured baseline-to-baseline
    distance of the laid-out lines. With the defaults that is about
    `leading + cap height`, not `leading + font size`, which is 20–25% too
    tall.
  - Single-line paragraphs use `leading + cap height`.
  - PowerPoint puts the first baseline at `box top + spcPts − descent`
    (pagelayout's DrawingML layout does the same), so move the box up by
    the difference from Typst's first baseline.
- **Paragraph properties:**
  - alignment and justification;
  - first-line and hanging indent, read from line 0's x offset (whether
    the first line was indented isn't stored on `ParElem`);
  - `spcBef`/`spcAft` from block spacing;
  - RTL from the text direction. `TextItem` has no direction and glyphs are
    already in visual order, so use the paragraph's resolved direction.
- **Run properties:**
  - family, size, bold/italic, colour and alpha, highlight, BCP-47 `lang`, and
    the latin/ea/cs font slots;
  - underline, strike and highlight become run properties, and the shapes
    that drew them are removed, so they don't appear twice;
  - synthesised `super`/`sub` already shrink the text and shift the baseline.
    Write the original size with DrawingML `baseline`, so the text isn't
    shrunk twice. OpenType `sups`/`subs` keep their size.
  - Weights other than regular and bold use the face's full name (e.g. "Inter
    SemiBold") when installed, otherwise the nearest of regular and bold, with
    a warning. Variable fonts take weight and slant from the font variations,
    not from `FontInfo.variant`.
- **Theme fonts.** Set the major and minor fonts to the document's heading and
  body fonts, so restyling in PowerPoint behaves as a person would expect.
- **Rotation and skew.** Rotated text uses `xfrm rot`. Skewed text gets no skew
  and a warning.

### 3.3 Slides, titles and layouts

- **Pages.** Each page becomes a slide, using the first page's size.
  - Mixed sizes are scaled to fit with a warning, or rejected.
  - Pages over 56 in are scaled down with a warning.
- **Titles in plain documents.** The first heading at slide-title level goes
  into the `title` placeholder of a "Title Only" layout.
- **Touying titles.** Touying hides the real heading (`place(hide(heading))`):
  the tag stays, the text is gone. The visible title is drawn as plain text
  in the page header.
  - Take the title text from the hidden heading tag.
  - Find the header text that matches it and drop it from the header
    artifacts. The title then exists once, in the placeholder.
  - Touying's `title-slide()` has no heading. Use the "Title Slide" layout
    for it when the slide matches touying's title-slide structure, and
    otherwise leave it as text boxes.
- **Other content.** All other text goes in free text boxes.
- **Backgrounds.** The page fill becomes the slide background. A solid fill
  shared by every page goes on the master (`set_master_background_mut`).

### 3.4 Other mappings

- **Lists:**
  - `buChar` with the actual marker glyph (from the `ListItemLabel` text), or
    `buAutoNum` with a matching scheme and start value;
  - bullet font, size and colour from the marker's run (`bullet_font`,
    `bullet_size`, `bullet_color`);
  - `lvl` from nesting, and margins from the marker and body x offsets.
  - Terms lists become paragraphs with a bold term run and a hanging indent.
- **Tables:**
  - `a:tbl` with column widths and row heights from layout;
  - `gridSpan`/`rowSpan` merges from the `CellGrid`;
  - cell fill, insets, alignment and per-side borders, applying the grid's
    stroke precedence;
  - the header row flag when the grid has a header.
- **Shapes** (classified as in §3.1):
  - `rect` and `roundRect` (with adjust), `ellipse`, `line`, and `custGeom`
    with points relative to the shape box.
  - Even-odd fill rule and gradients that are relative to the parent get the
    closest native form and a warning.
- **Paint:**
  - Colours are converted with `color.to_rgb()` (sRGB plus alpha, through
    `Color::with_alpha`).
  - For linear and radial gradients, add stops to approximate interpolation
    in Oklab and other spaces (port the `svg/paint.mbt` helpers). Radial
    gradients use `fillToRect` for their centre.
  - Conic gradients become the nearest linear gradient, and tiling becomes a
    solid fill of its average colour. Both get a warning.
- **Clipping:**
  - An image inside a clip uses picture `srcRect` cropping, plus
    `roundRect`/`ellipse` geometry when the clip is a rounded rect or an
    ellipse.
  - Any other clip is dropped with a warning.
- **Images:**
  - PNG, JPEG and GIF are kept as they are. Webp and `Pixel` images are
    encoded to PNG, after converting ICC colour to sRGB.
  - SVG becomes `svgBlip` plus a PNG fallback.
  - PDF images become SVG through `hayro_svg`, plus PNG.
  - Media goes through `embed_image_mut`, which de-duplicates by content.
- **Equations:**
  - The MathML route is dropped. `html/mathml.mbt` needs an engine and style
    chain that a `PagedDocument` doesn't have. It also drops skewed
    fractions, bars, cancel, matrix augment and equation numbers, which OMML
    can express.
  - Convert to OMML directly.
    - Preferred: from the math layout items (`MathItem`, 18 `MathKind`
      variants), kept per equation location during layout behind an
      export option.
    - Fallback: from `EquationElem.body` in the tag, for when no items were
      kept. This handles the standard math syntax but not `context` or
      custom show rules.
  - Inline equations sit in the paragraph as `MathContent`. Display equations
    get their own paragraph in `m:oMathPara`.
  - Constructs that can't be mapped use OMML's linear format, with a warning.
- **Code (`raw` blocks):** a monospace text box, with syntax colours as run
  colours and lines as paragraphs.
- **Links:**
  - Hyperlinks go on text runs. Links on non-text content become
    `ShapeHyperlink`s.
  - `Location` targets are resolved through `paged_introspector()`, as in
    `pdf/link.mbt`, and become slide jumps.
  - Targets are remapped for `--pages`, and dropped when the target page is
    excluded.

### 3.5 Presentation features and assembly

- **Assembly.** Create every slide before filling any, so slide links to later
  slides resolve.
- **Notes.** By default touying writes notes as `<pdfpc>` metadata
  (`(t: "Note", v: ...)`). Read them through `paged_introspector()` and write
  them with `set_notes_paragraphs_mut`.
  - With `show-notes-on-second-screen`, the page is twice as wide and the
    notes are drawn on it. Detect that, crop to the slide half, and take the
    notes from the metadata.
  - Notes for one subslide (`speaker-note(subslide: N)`) are joined when
    subslides merge.
- **Subslides.** `#pause`/`#uncover` produce consecutive pages for one logical
  slide.
  - Merging them into one slide with appear animations is **opt-in**
    (`merge_subslides`).
  - Merge only when each step adds whole blocks or whole paragraphs at fixed
    positions. PowerPoint animates whole shapes or paragraphs, not runs.
  - Mid-paragraph `#pause`, `#only` (which moves content),
    `#alternatives`, colour-changing covers and `#touying-equation` keep one
    slide per page.
- **Sections and metadata.** Touying sections map to PowerPoint sections. The
  document title, author, keywords and date go into the core properties.

## 4. Integration

- The library function and `doc/` export ship first. The CLI stays identical
  to upstream.
- Add the CLI later:
  - `--format pptx` and the `.pptx` extension;
  - dispatch in `cli/compile.mbt` (format selection, the binary-stdout guard
    and export). `OutputFormat::is_paged` is unused today.
  - `scripts/gen_cli_help.mbtx` scrapes the upstream `typst` binary, which has
    no pptx. Add a post-processing step there that inserts the pptx format,
    rather than editing `cli/help_gen.mbt`.
- Options: `page_size_policy`, `merge_subslides` (off by default), `strict`
  (warnings become errors).
- There is no "outlines" mode and no fallback DPI.

## 5. Phases

| # | Scope | Days | Difficulty |
| --- | --- | --- | --- |
| 0 | office.mbt APIs (§2.1). Done; released as `pptx@0.2.0` | 7–11 (spent) | Medium–High |
| 1 | Package, `Warned` API, slide sizes, backgrounds, dependency smoke test, assembly with slides created first | 2–3 | Easy |
| 2 | Structure walker (§3.1) with block-tree snapshot tests | 7–11 | Very hard |
| 3 | Text boxes, paragraphs and runs, theme fonts (§3.2) | 6–9 | Hard |
| 4 | Titles (including touying) and layouts, lists | 3–5 | Medium–High |
| 5 | Shape classification, shapes and paint, shapes that hold text | 5–7 | Medium–High |
| 6 | Images, clip-as-crop, links, metadata | 2–3 | Easy |
| 7 | Tables | 4–6 | Medium–High |
| 8 | Equations → OMML | 8–12 | Very hard |
| 9 | Code blocks, notes, sections, opt-in subslide merging | 4–6 | Hard |
| V | Verification harness and CI (§6) | 5–8 | Medium–High |

The MVP is phases 1–6 plus the core of V.

Each phase is reviewed independently before commit. Use a subagent, or
`agy --model gemini-4-neon-high` in sandboxed read-only mode. Give the
reviewer the diff and the sources, not our conclusions.

## 6. Verification

Pixel comparison doesn't fit, because PowerPoint lays the text out itself.
Verification instead checks structure, content, placement and editability.

### 6.1 Gates (every commit)

```sh
moon fmt
moon check --target native --deny-warn
moon check --target wasm --deny-warn
moon test pptx --target native -j16
```

### 6.2 Block-tree snapshots

The walker (§3.1) is checked by `inspect` snapshots of the block tree for
small focused documents:

- headings, nested lists, enums with `start`, terms;
- tables with spans, repeated headers, rowspans and a cell broken across
  pages;
- figures with captions, floats, footnotes, inline and display math;
- links inside paragraphs, paragraphs split across pages, overlapping styled
  spans across a paragraph break;
- `place`d content, headers, footers and foreground;
- untagged shapes: rect, rounded rect, ellipse, polygon, and a filled box
  holding text;
- a touying slide with a hidden heading and a header title.

This is the main regression net.

### 6.3 Content and structure oracle (`pptx` stage, 2299-case paged corpus, no goldens)

Export each case, re-open it with `Presentation::open`, then check it
against **ground truth taken from the frames, independently of the walker**.
Comparing against the block tree would be circular: a block the walker
drops would be missing on both sides.

- **Text:** for each slide, the text boxes in reading order (plus table
  cells and equation text through `MathZone::plain_text`) equal the page's
  `FrameItem::Text` content, apart from whitespace normalisation.
  - Hidden frames and artifacts are left out only where the exporter drops
    them on purpose (for example a touying header title that moved to the
    placeholder).
  - Nothing is lost or duplicated.
- **Structure:**
  - the number of headings equals the number of titles plus heading
    paragraphs;
  - list items, levels and numbering match;
  - tables match in rows, columns, spans and cell text;
  - every equation is present as `MathContent`;
  - links match: URL or slide, through `hyperlink_target`.
- **Native output (lint):**
  - pictures appear only for author images;
  - no glyph outlines, so no `custGeom` inside text runs;
  - no decoration drawn both as a run property and as a shape;
  - no shapes of zero or negative size;
  - shape ids are unique, and every `r:id` resolves;
  - no slide is over 56 in;
  - every warning comes with a reason.
- **Placement:**
  - each block's `off`/`ext` matches its Typst bbox within a tolerance, after
    the first-line offset (§3.2) and in the slide's coordinates for rotated
    groups;
  - text boxes may be taller than their bbox, within the slack allowed;
  - no unintended overlap between text boxes.

Wire it without goldens, like the `recompile` and `edsl` stages. Run it in
release mode and record its time. Add its count to `scripts/ci/stages.tsv`.
Allowed failures go to `known_failures/pptx.txt`, only in listed
categories (expected degradations such as tiling or conic gradients), so a
regression can't hide there.

### 6.4 Fit check (text re-wrap risk)

Re-laying out the boxes with Typst's own engine would prove nothing: Typst
breaks lines optimally and PowerPoint greedily, and their line heights
differ. Instead:

- Lay out each exported text box with office.mbt's pagelayout DrawingML text
  layout (`pagelayout/pptx/text.mbt`). It models `spcPts`/`spcPct` line
  heights, bullets and greedy wrapping. Use it from the test harness only.
- Check that the line count matches Typst's and the text fits in the box.
- Add a cheap invariant for every box: width at least the widest Typst line,
  and height at least the measured text height plus the first-line offset.

PowerPoint can still differ. That is measured in §6.6.

### 6.5 Schema validation

office.mbt's OpenXML SDK validator (`scripts/validate_pptx.sh`, Office2021,
DocumentFormat.OpenXml 3.0.2, .NET 8 through `ensure_dotnet.sh`) must report
zero errors on:

- the touying decks;
- the showcase pages;
- one probe per feature.

It covers `mc:AlternateContent`/OMML. Our CI has to provide it without
fetching at test time. Either pin office.mbt's validator tool and .NET in the
CI image, or vendor the small `tools/openxml-validator` project. Decide this
in phase V.

### 6.6 Real decks in real viewers

- **Corpus:** the 12 touying decks that compile (`error-heading-level.typ`
  fails on purpose), plus a few hand-written lecture and report decks.
- **Fonts:** the bundled fonts have no sans-serif face, and touying themes
  ask for sans fonts. Render the corpus with a pinned font set available to
  both our `render` stage and LibreOffice (for example the bundled fonts plus
  a pinned sans family). Otherwise LibreOffice substitutes fonts and the
  comparison measures that instead.
- **Automated:** LibreOffice headless with an isolated profile and the pinned
  fonts renders the decks to PNG.
  - Compare against the `render` stage with a loose SSIM threshold and
    per-box overlap checks, to catch gross layout errors and overflowing
    text.
  - Report the line-break difference rate per deck.
  - `handout-notes.typ` is compared with second-screen notes off.
- **Manual, before each release:** open the decks in PowerPoint (Mac and
  Windows), Keynote and Google Slides. Checklist:
  - no repair prompt;
  - the title is in the title placeholder ("Reset slide" keeps it);
  - bullets indent and outdent with Tab, and keep their style;
  - table cells can be edited;
  - equations open in the equation editor;
  - links work;
  - notes are present;
  - changing the theme fonts restyles the text;
  - no text overflows.
- **Editability A/B (once per milestone):** for one touying deck, rebuild it
  by hand in PowerPoint and compare the shape counts, placeholders used and
  text-box counts with the exported deck.

### 6.7 Release and performance

- `scripts/ci/package_smoke.sh` calls the pptx export on native and wasm.
- Benchmark `bench/long.typ` (24 pages) and the 43-page deck from
  `moonx bench/mkdeck.mbtx` (generated in the benchmark step). Record export
  time, zip size, and shapes per slide (a lower count is more human-like).

## 7. Open decisions

1. ~~Release `pptx@0.2.0`.~~ Done: office.mbt #676 and #677.
2. Subslide merging: deferred to phase 9 (MVP first). The recommendation
   stays opt-in, merging only when every step adds whole blocks and falling
   back to one slide per page with a warning otherwise.
3. Weights other than regular and bold: use the full face name (exact, but
   depends on installed fonts) or round to regular/bold (portable)?
4. Equations: keep `MathItem`s per equation during layout behind an export
   option (preferred), or convert from `EquationElem.body` only?
5. CLI timing. Recommendation: library and `doc/` first.
