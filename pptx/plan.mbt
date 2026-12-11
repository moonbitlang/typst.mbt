// Stage 2: the slide model.
//
// Positions and sizes are in EMU (English Metric Units, 12700 per point).
// The model holds no office.mbt types, so changes to that API stay in
// `emit`.

///|
let emu_per_pt : Double = 12700.0

///|
/// PowerPoint's smallest slide side, 1 in.
let min_slide_emu : Int64 = 914_400L

///|
/// PowerPoint's largest slide side, 56 in.
let max_slide_emu : Int64 = 51_206_400L

///|
priv struct DeckPlan {
  /// The slide width in EMU.
  width : Int64
  /// The slide height in EMU.
  height : Int64
  /// A background shared by every slide, set on the master.
  master_background : FillPlan?
  slides : Array[SlidePlan]
  properties : PropertiesPlan
}

///|
priv struct SlidePlan {
  /// The slide's own background; `None` shows the master's.
  background : FillPlan?
}

///|
#derive(Eq)
priv enum FillPlan {
  SolidPlan(Rgba)
}

///|
/// An sRGB colour with alpha, each 0 to 255.
#derive(Eq)
priv struct Rgba {
  r : Int32
  g : Int32
  b : Int32
  a : Int32
}

///|
/// The document metadata, as the core properties hold it.
priv struct PropertiesPlan {
  title : String?
  creator : String?
  description : String?
  keywords : String?
  /// A W3CDTF date or date and time.
  created : String?
}

///|
fn plan_deck(
  info : @library.DocumentInfo,
  pages : Array[PageModel],
  options : PptxOptions,
  warnings : Array[@library.SourceDiagnostic],
) -> DeckPlan {
  let (width, height) = plan_sizes(pages, warnings)
  let fills = plan_fills(pages, warnings)
  let shared = fills.length() > 0 &&
    fills[0] is Some(_) &&
    fills.iter().all(fill => fill == fills[0])
  let master_background = if shared { fills[0] } else { None }
  let slides = fills.map(fill => {
    background: if shared {
      None
    } else {
      fill
    },
  })
  {
    width,
    height,
    master_background,
    slides,
    properties: plan_properties(info, options),
  }
}

///|
/// The slide size, in EMU.
///
/// The first page sets it, scaled into PowerPoint's limits when needed. A
/// deck has one slide size, so pages of another size are reported; phase 3
/// places their content scaled to fit and centred.
fn plan_sizes(
  pages : Array[PageModel],
  warnings : Array[@library.SourceDiagnostic],
) -> (Int64, Int64) {
  guard pages.length() > 0 else {
    // PowerPoint's default 4:3 slide.
    return (9_144_000L, 6_858_000L)
  }
  let min = min_slide_emu.to_double()
  let max = max_slide_emu.to_double()
  let (w0, h0) = page_emu(pages[0].size)
  // Scale the whole deck into PowerPoint's limits.
  let mut s = 1.0
  if w0 > max || h0 > max {
    s = @cmp.minimum(max / w0, max / h0)
    warnings.push(
      @library.SourceDiagnostic::warning(
        @syntax.DiagSpan::detached(),
        "the pages are larger than PowerPoint's largest slide (56 in)",
      ).with_hint("the slides are scaled down to fit"),
    )
  } else if w0 < min || h0 < min {
    let up = @cmp.maximum(min / w0, min / h0)
    if w0 * up <= max && h0 * up <= max {
      s = up
      warnings.push(
        @library.SourceDiagnostic::warning(
          @syntax.DiagSpan::detached(),
          "the pages are smaller than PowerPoint's smallest slide (1 in)",
        ).with_hint("the slides are scaled up to fit"),
      )
    }
  }
  let width = clamp_slide(w0 * s)
  let height = clamp_slide(h0 * s)
  if width.to_double() != (w0 * s).round() ||
    height.to_double() != (h0 * s).round() {
    warnings.push(
      @library.SourceDiagnostic::warning(
        @syntax.DiagSpan::detached(),
        "the pages' aspect ratio is outside what PowerPoint supports (1:56 to 56:1)",
      ).with_hint(
        "the slides have the nearest supported shape and the pages are scaled to fit",
      ),
    )
  }
  let resized = []
  for i, page in pages {
    let (w, h) = page_emu(page.size)
    if (w - w0).abs() > 1.0 || (h - h0).abs() > 1.0 {
      resized.push(i + 1)
    }
  }
  if resized.length() > 0 {
    let shown = resized[:@cmp.minimum(resized.length(), 5)]
      .iter()
      .map(n => n.to_string())
      .collect()
      .join(", ")
    let list = if resized.length() > 5 {
      "\{shown}, … (\{resized.length()} pages)"
    } else {
      shown
    }
    let which = if resized.length() == 1 {
      "page \{list} is"
    } else {
      "pages \{list} are"
    }
    warnings.push(
      @library.SourceDiagnostic::warning(
        @syntax.DiagSpan::detached(),
        "a PPTX deck has one slide size, but the pages have different sizes",
      ).with_hint("\{which} scaled to fit the size of the first page"),
    )
  }
  (width, height)
}

///|
/// The size of a page in EMU, at least one EMU on each side.
fn page_emu(size : @library.Size) -> (Double, Double) {
  (
    @cmp.maximum(size.x.to_pt() * emu_per_pt, 1.0),
    @cmp.maximum(size.y.to_pt() * emu_per_pt, 1.0),
  )
}

///|
fn clamp_slide(emu : Double) -> Int64 {
  let emu = emu.round().to_int64()
  if emu < min_slide_emu {
    min_slide_emu
  } else if emu > max_slide_emu {
    max_slide_emu
  } else {
    emu
  }
}

///|
/// The background of each page.
fn plan_fills(
  pages : Array[PageModel],
  warnings : Array[@library.SourceDiagnostic],
) -> Array[FillPlan?] {
  let mut gradient_warned = false
  let mut tiling_warned = false
  pages.map(page => {
    match page.fill {
      None => None
      Some(Solid(color)) => Some(SolidPlan(rgba(color)))
      Some(Gradient(gradient)) => {
        if !gradient_warned {
          gradient_warned = true
          warnings.push(
            @library.SourceDiagnostic::warning(
              @syntax.DiagSpan::detached(),
              "PPTX export does not support gradient page backgrounds yet",
            ).with_hint("the slide background is the gradient's middle colour"),
          )
        }
        Some(SolidPlan(rgba(gradient.sample(Ratio(@library.Ratio::new(0.5))))))
      }
      Some(Tiling(_)) => {
        if !tiling_warned {
          tiling_warned = true
          warnings.push(
            @library.SourceDiagnostic::warning(
              @syntax.DiagSpan::detached(),
              "PowerPoint has no equivalent of a tiling page background",
            ).with_hint("the slide shows the master background instead"),
          )
        }
        None
      }
    }
  })
}

///|
fn rgba(color : @library.Color) -> Rgba {
  let c = @library.Color::Process(Rgb(color.to_rgb())).to_vec4_u8()
  { r: c[0], g: c[1], b: c[2], a: c[3], }
}

///|
fn plan_properties(
  info : @library.DocumentInfo,
  options : PptxOptions,
) -> PropertiesPlan {
  // An explicit date has no time zone; the timestamp option has one.
  let created = match info.date {
    Custom(date) => date.bind(d => w3cdtf(d, None))
    Auto => options.timestamp.bind(t => w3cdtf(t.datetime, Some(t.offset)))
  }
  {
    title: info.title,
    creator: if info.author.length() > 0 {
      Some(info.author.join(", "))
    } else {
      None
    },
    description: info.description,
    keywords: if info.keywords.length() > 0 {
      Some(info.keywords.join(", "))
    } else {
      None
    },
    created,
  }
}

///|
/// A date as W3CDTF.
///
/// W3CDTF needs a time zone whenever it has a time. With `offset` (minutes
/// east of UTC) the time is written with it. Without one (Typst datetimes
/// carry no time zone), only the date is written rather than claiming UTC.
fn w3cdtf(date : @library.Datetime, offset : Int32?) -> String? {
  guard date.year() is Some(year) &&
    year >= 0 &&
    year <= 9999 &&
    date.month() is Some(month) &&
    date.day() is Some(day) else {
    return None
  }
  let ymd = "\{pad(year, 4)}-\{pad(month, 2)}-\{pad(day, 2)}"
  match (offset, date.hour(), date.minute(), date.second()) {
    (Some(offset), Some(h), Some(m), Some(s)) => {
      let zone = if offset == 0 {
        "Z"
      } else {
        let sign = if offset < 0 { "-" } else { "+" }
        let o = offset.abs()
        "\{sign}\{pad(o / 60, 2)}:\{pad(o % 60, 2)}"
      }
      Some("\{ymd}T\{pad(h, 2)}:\{pad(m, 2)}:\{pad(s, 2)}\{zone}")
    }
    _ => Some(ymd)
  }
}

///|
fn pad(n : Int32, width : Int32) -> String {
  let s = n.to_string()
  "0".repeat(width - s.length()) + s
}

///|
/// Report what the export does not carry yet, once per kind, at the first
/// located element of that kind.
///
/// Later phases replace each of these with an emitter or a native
/// degradation (plan §0.1).
fn report_pending(
  pages : Array[PageModel],
  warnings : Array[@library.SourceDiagnostic],
) -> Unit {
  let pending : Map[String, @syntax.Span] = Map([])
  for page in pages {
    find_pending(page.root, @syntax.Span::detached(), pending)
  }
  for message, span in pending {
    warnings.push(@library.SourceDiagnostic::warning_at(span, message))
  }
}

///|
fn find_pending(
  block : Block,
  outer : @syntax.Span,
  pending : Map[String, @syntax.Span],
) -> Unit {
  let span = if block.span().is_detached() { outer } else { block.span() }
  // Content that draws nothing (hidden content, a hidden touying heading)
  // loses nothing.
  if block.kind.pending() is Some(what) && has_leaves(block) {
    note_pending(pending, "PPTX export does not support \{what} yet", span)
  }
  for child in block.children {
    match child {
      Sub(sub) => find_pending(sub, span, pending)
      Leaf(Text(text)) => {
        let first = if text.glyphs.length() > 0 {
          text.glyphs[0].span
        } else {
          @syntax.Span::detached()
        }
        let at = if first.is_detached() { span } else { first }
        note_pending(pending, "PPTX export does not support text yet", at)
      }
      Leaf(Shape(_, at)) =>
        note_pending(
          pending,
          "PPTX export does not support shapes yet",
          if at.is_detached() {
            span
          } else {
            at
          },
        )
      Leaf(Image(_, _, at)) =>
        note_pending(
          pending,
          "PPTX export does not support images yet",
          if at.is_detached() {
            span
          } else {
            at
          },
        )
      // Links sit on text, which is reported already.
      Leaf(Link(_, _)) => ()
      Leaf(Group(_) | Tag(_)) => ()
    }
  }
}

///|
/// Record the first located span of a message, or a detached one when none
/// has a location.
fn note_pending(
  pending : Map[String, @syntax.Span],
  message : String,
  span : @syntax.Span,
) -> Unit {
  match pending.get(message) {
    None => pending[message] = span
    Some(old) if old.is_detached() && !span.is_detached() =>
      pending[message] = span
    Some(_) => ()
  }
}

///|
/// What a block is, for the warning that the export does not carry it yet;
/// `None` for blocks that only structure the tree.
fn BlockKind::pending(self : BlockKind) -> String? {
  match self {
    Root | Detached(_) => None
    Artifact(kind) =>
      Some(
        match kind {
          Header => "page headers"
          Footer => "page footers"
          Watermark => "watermarks"
          Background => "page background content"
          PageNumber => "page numbers"
          Pagination => "pagination artifacts"
          Hidden => "hidden content"
          Other => "artifacts"
        },
      )
    DocTitle => Some("document titles")
    Heading => Some("headings")
    Par => Some("paragraphs")
    List(kind) =>
      Some(
        match kind {
          Bullet => "lists"
          Numbered => "numbered lists"
          Terms => "term lists"
          Bibliography => "bibliographies"
        },
      )
    ItemLabel | ItemBody | TermLabel | TermBody | BibEntry => None
    Outline | OutlineEntry => Some("outlines")
    Figure | Caption => Some("figures")
    Image => Some("images")
    Equation => Some("equations")
    Table | TableCell(_) => Some("tables")
    Grid | GridCell(_) => Some("grids")
    Quote => Some("quotes")
    Code(_) | CodeLine => Some("raw text")
    Footnote | FootnoteEntry => Some("footnotes")
    Float => Some("floating placement")
    Inline(kind) =>
      Some(
        match kind {
          Strong => "strong text"
          Emph => "emphasized text"
          Underline => "underlines"
          Overline => "overlines"
          Strike => "strikethrough"
          Highlight => "highlights"
          Sub => "subscripts"
          Super => "superscripts"
          Link => "links"
        },
      )
  }
}
