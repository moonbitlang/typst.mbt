// End-to-end: Typst markup, compiled and exported, then reopened with
// office.mbt.

///|
fn export_markup(
  markup : String,
  options~ : @pptx.PptxOptions = @pptx.PptxOptions::default(),
) -> (@presentation.Presentation?, Array[String], Array[String]) raise {
  let report = @doc.Document([@doc.Markup(markup)]).compile_paged(
    @doc.DocWorld::in_memory(),
  )
  guard report.errors.length() == 0 else {
    fail(report.errors.map(e => e.message).join(" | "))
  }
  let exported = report.pptx(options~)
  let deck = match exported.output() {
    Some(bytes) => Some(@presentation.Presentation::open(bytes.to_fixedarray()))
    None => None
  }
  (
    deck,
    exported.warnings.map(w => w.message),
    exported.errors.map(e => e.message),
  )
}

///|
fn background(deck : @presentation.Presentation, slide : Int32) -> String raise {
  match deck.slide_at(slide).background {
    None => "inherit"
    Some(Properties(p)) => @debug.to_string(p.fill)
    Some(StyleReference(i, _)) => "style \{i}"
  }
}

///|
test "every page becomes a slide of the page's size" {
  let (deck, warnings, errors) = export_markup(
    (
      #|#set page(width: 960pt, height: 540pt)
      #|#pagebreak()
      #|#pagebreak()
    ),
  )
  guard deck is Some(deck) else { fail("no deck: " + errors.join(" | ")) }
  inspect(deck.slide_count(), content="3")
  inspect(deck.slide_w(), content="Emu(12192000)")
  inspect(deck.slide_h(), content="Emu(6858000)")
  debug_inspect(warnings, content="[]")
}

///|
test "a shared page fill becomes the master background" {
  let (deck, _, _) = export_markup(
    (
      #|#set page(width: 960pt, height: 540pt, fill: rgb("#102030"))
      #|#pagebreak()
    ),
  )
  guard deck is Some(deck) else { fail("no deck") }
  let master = match deck.master_background(0) {
    Some(Properties(p)) => @debug.to_string(p.fill)
    _ => "other"
  }
  inspect(
    master,
    content=(
      #|Some(SolidFill({ base: Srgb({ r: 16, g: 32, b: 48 }), transforms: [], extension: [] }))
    ),
  )
  inspect(background(deck, 0), content="inherit")
  inspect(background(deck, 1), content="inherit")
}

///|
test "page fills that differ stay on their slides" {
  let (deck, _, _) = export_markup(
    (
      #|#set page(width: 960pt, height: 540pt, fill: rgb("#102030"))
      #|#pagebreak()
      #|#set page(fill: none)
      #|#pagebreak()
      #|#set page(fill: rgb("#ff000080"))
    ),
  )
  guard deck is Some(deck) else { fail("no deck") }
  inspect(deck.slide_count(), content="3")
  inspect(
    background(deck, 0),
    content=(
      #|Some(SolidFill({ base: Srgb({ r: 16, g: 32, b: 48 }), transforms: [], extension: [] }))
    ),
  )
  inspect(background(deck, 1), content="inherit")
  inspect(
    background(deck, 2),
    content=(
      #|Some(
      #|  SolidFill(
      #|    {
      #|      base: Srgb({ r: 255, g: 0, b: 0 }),
      #|      transforms: [Alpha(Percentage(50.196))],
      #|      extension: [],
      #|    },
      #|  ),
      #|)
    ),
  )
}

///|
test "gradient and tiling page fills degrade with a warning" {
  let (deck, warnings, _) = export_markup(
    (
      #|#set page(width: 960pt, height: 540pt, fill: gradient.linear(red, blue))
      #|#pagebreak()
      #|#set page(fill: tiling(size: (10pt, 10pt))[x])
    ),
  )
  guard deck is Some(deck) else { fail("no deck") }
  inspect(
    background(deck, 0),
    content=(
      #|Some(
      #|  SolidFill(
      #|    {
      #|      base: Srgb({ r: 163, g: 112, b: 149 }),
      #|      transforms: [],
      #|      extension: [],
      #|    },
      #|  ),
      #|)
    ),
  )
  inspect(background(deck, 1), content="inherit")
  debug_inspect(
    warnings,
    content=(
      #|[
      #|  "PPTX export does not support gradient page backgrounds yet",
      #|  "PowerPoint has no equivalent of a tiling page background",
      #|]
    ),
  )
}

///|
test "content that is not exported yet is reported once per kind" {
  let (deck, warnings, _) = export_markup(
    (
      #|Some text. #rect() #rect()
      #|#pagebreak()
      #|- An item
      #|- Another item
    ),
  )
  inspect(deck is Some(_), content="true")
  debug_inspect(
    warnings,
    content=(
      #|[
      #|  "PPTX export does not support shapes yet",
      #|  "PPTX export does not support lists yet",
      #|]
    ),
  )
}

///|
test "strict export turns warnings into errors" {
  let (deck, warnings, errors) = export_markup(
    "- An item",
    options=@pptx.PptxOptions::new(strict=true),
  )
  inspect(deck is Some(_), content="false")
  debug_inspect(warnings, content="[]")
  debug_inspect(
    errors,
    content=(
      #|["PPTX export does not support lists yet"]
    ),
  )
}

///|
test "document metadata goes into the core properties" {
  let (deck, _, _) = export_markup(
    (
      #|#set document(
      #|  title: "Quarterly review",
      #|  author: ("Ada", "Grace"),
      #|  description: "Numbers",
      #|  keywords: ("q4", "review"),
      #|  date: datetime(year: 2026, month: 12, day: 11),
      #|)
    ),
  )
  guard deck is Some(deck) else { fail("no deck") }
  let core = deck.core_properties()
  debug_inspect(
    [
      core.title,
      core.creator,
      core.description,
      core.keywords,
      core.created,
      core.modified,
      core.last_modified_by,
    ],
    content=(
      #|[
      #|  Some("Quarterly review"),
      #|  Some("Ada, Grace"),
      #|  Some("Numbers"),
      #|  Some("q4, review"),
      #|  Some("2026-12-11"),
      #|  Some("2026-12-11"),
      #|  Some("Ada, Grace"),
      #|]
    ),
  )
}

///|
test "an auto date uses the timestamp option, and none is written without it" {
  let (deck, _, _) = export_markup("")
  guard deck is Some(deck) else { fail("no deck") }
  debug_inspect(deck.core_properties().created, content="None")
  let time = @library.Datetime::from_ymd_hms(2026, 12, 11, 9, 30, 0).unwrap()
  let (deck, _, _) = export_markup(
    "",
    options=@pptx.PptxOptions::new(
      timestamp=@pptx.Timestamp::new_local(time, 60).unwrap(),
    ),
  )
  guard deck is Some(deck) else { fail("no deck") }
  debug_inspect(
    deck.core_properties().created,
    content="Some(\"2026-12-11T09:30:00+01:00\")",
  )
  // An explicit `none` date wins over the timestamp.
  let (deck, _, _) = export_markup(
    "#set document(date: none)",
    options=@pptx.PptxOptions::new(timestamp=@pptx.Timestamp::new_utc(time)),
  )
  guard deck is Some(deck) else { fail("no deck") }
  debug_inspect(deck.core_properties().created, content="None")
}

///|
test "the same document gives the same bytes" {
  let compile = () => {
    @doc.Document([
      @doc.Markup(
        (
          #|#set page(fill: rgb("#102030"))
          #|#set document(title: "Same")
          #|#pagebreak()
        ),
      ),
    ])
    .compile_paged(@doc.DocWorld::in_memory())
    .pptx()
    .output()
  }
  inspect(compile() == compile(), content="true")
}

///|
test "warnings point at the content and strict errors keep the location" {
  let report = @doc.Document([@doc.Markup("- An item\n\n#rect()")]).compile_paged(
    @doc.DocWorld::in_memory(),
  )
  let lenient = report.pptx()
  inspect(lenient.warnings.length(), content="2")
  inspect(lenient.warnings[0].location is Some(_), content="true")
  let strict = report.pptx(options=@pptx.PptxOptions::new(strict=true))
  inspect(strict.errors.length(), content="2")
  let error = strict.errors[0]
  inspect(error.severity is Error, content="true")
  inspect(
    error.location.map(l => l.describe()) ==
    lenient.warnings[0].location.map(l => l.describe()),
    content="true",
  )
  debug_inspect(
    error.hints.map(h => h.message),
    content=(
      #|["strict PPTX export turns warnings into errors"]
    ),
  )
}

///|
test "content that draws nothing gives no warning" {
  let (_, warnings, _) = export_markup(
    (
      #|#hide[Hidden words]
      #|#place(hide[= Slide title])
    ),
  )
  debug_inspect(warnings, content="[]")
}

///|
/// A slide's XML.
fn slide_xml(deck : @presentation.Presentation, slide : Int32) -> String raise {
  @utf8.decode(Bytes::from_array(deck.slide_at(slide).serialize()))
}

///|
/// The text body of a shape, as written.
fn text_body_xml(xml : String, name : String) -> String {
  let start = xml.find("name=\"\{name}\"").unwrap_or(0)
  let rest = xml[start:].to_owned()
  let body = rest.find("<p:txBody>").unwrap_or(0)
  let end = rest.find("</p:txBody>").unwrap_or(rest.length())
  rest[body:end + "</p:txBody>".length()].to_owned()
}

///|
test "text becomes text boxes that PowerPoint can edit" {
  let (deck, warnings, _) = export_markup(
    (
      #|#set page(width: 400pt, height: 300pt, margin: 20pt)
      #|#show heading: set text(font: "New Computer Modern")
      #|= Title
      #|Body text with *bold* and #text(font: "DejaVu Sans Mono")[mono]. \
      #|Next line.
    ),
  )
  debug_inspect(warnings, content="[]")
  let deck = deck.unwrap()
  let shapes = deck.slide_at(0).shapes.map(shape => {
    guard shape is AutoShape(auto) else { return "other" }
    let text = auto.text_body.map(body => {
      body.paragraphs.map(p => p.plain_text()).join(" | ")
    })
    "\{auto.name} \{auto.is_text_box()} \{text.unwrap_or("")}"
  })
  debug_inspect(
    shapes,
    content=(
      #|[
      #|  "TextBox 1 true Title",
      #|  "TextBox 2 true Body text with bold and mono.\nNext line.",
      #|]
    ),
  )
  let theme = deck.themes()[0].font_scheme
  inspect(
    "\{theme.major_font.latin} / \{theme.minor_font.latin}",
    content=(
      #|NewComputerModern10 / Libertinus Serif
    ),
  )
  inspect(
    text_body_xml(slide_xml(deck, 0), "TextBox 2"),
    content=(
      #|<p:txBody><a:bodyPr wrap="square" lIns="0" tIns="0" rIns="0" bIns="0" anchor="t"><a:noAutofit/></a:bodyPr><a:lstStyle/><a:p><a:pPr><a:lnSpc><a:spcPts val="1439"/></a:lnSpc></a:pPr><a:r><a:rPr lang="en" sz="1100" kern="100"><a:solidFill><a:srgbClr val="000000"/></a:solidFill><a:latin typeface="+mn-lt"/><a:ea typeface="+mn-ea"/><a:cs typeface="+mn-cs"/></a:rPr><a:t>Body text with </a:t></a:r><a:r><a:rPr lang="en" sz="1100" kern="100" b="1"><a:solidFill><a:srgbClr val="000000"/></a:solidFill><a:latin typeface="+mn-lt"/><a:ea typeface="+mn-ea"/><a:cs typeface="+mn-cs"/></a:rPr><a:t>bold</a:t></a:r><a:r><a:rPr lang="en" sz="1100" kern="100"><a:solidFill><a:srgbClr val="000000"/></a:solidFill><a:latin typeface="+mn-lt"/><a:ea typeface="+mn-ea"/><a:cs typeface="+mn-cs"/></a:rPr><a:t> and </a:t></a:r><a:r><a:rPr lang="en" sz="1100" kern="100"><a:solidFill><a:srgbClr val="000000"/></a:solidFill><a:latin typeface="DejaVu Sans Mono"/><a:ea typeface="DejaVu Sans Mono"/><a:cs typeface="DejaVu Sans Mono"/></a:rPr><a:t>mono</a:t></a:r><a:r><a:rPr lang="en" sz="1100" kern="100"><a:solidFill><a:srgbClr val="000000"/></a:solidFill><a:latin typeface="+mn-lt"/><a:ea typeface="+mn-ea"/><a:cs typeface="+mn-cs"/></a:rPr><a:t>.</a:t></a:r><a:br><a:rPr lang="en" sz="1100" kern="100"><a:solidFill><a:srgbClr val="000000"/></a:solidFill><a:latin typeface="+mn-lt"/><a:ea typeface="+mn-ea"/><a:cs typeface="+mn-cs"/></a:rPr></a:br><a:r><a:rPr lang="en" sz="1100" kern="100"><a:solidFill><a:srgbClr val="000000"/></a:solidFill><a:latin typeface="+mn-lt"/><a:ea typeface="+mn-ea"/><a:cs typeface="+mn-cs"/></a:rPr><a:t>Next line.</a:t></a:r><a:endParaRPr lang="en" sz="1100" kern="100"><a:solidFill><a:srgbClr val="000000"/></a:solidFill><a:latin typeface="+mn-lt"/><a:ea typeface="+mn-ea"/><a:cs typeface="+mn-cs"/></a:endParaRPr></a:p></p:txBody>
    ),
  )
}

///|
test "text properties stay within DrawingML's ranges" {
  let (deck, _, _) = export_markup(
    (
      #|#set page(width: 400pt, height: 300pt, margin: 21.37pt)
      #|#set par(hanging-indent: 1em)
      #|#highlight[Highlighted] text that wraps. #lorem(40)
      #|#rotate(360deg)[Full turn] #rotate(-90deg)[Quarter turn]
    ),
  )
  let xml = slide_xml(deck.unwrap(), 0)
  let found = (pattern : String) => {
    let values = []
    let mut rest = xml[:]
    while rest.find(pattern) is Some(i) {
      let after = rest[i + pattern.length():]
      let end = after.find("\"").unwrap_or(0)
      values.push(after[:end].to_owned())
      rest = after
    }
    values
  }
  // PowerPoint draws a highlight opaque: Typst's translucent yellow, on
  // white.
  debug_inspect(
    found("<a:highlight><a:srgbClr val=\""),
    content=(
      #|["FFFE69"]
    ),
  )
  debug_inspect(
    found(" rot=\""),
    content=(
      #|["16200000"]
    ),
  )
  debug_inspect(
    found(" marL=\""),
    content=(
      #|["139700"]
    ),
  )
  debug_inspect(
    found(" indent=\""),
    content=(
      #|["-139700"]
    ),
  )
}
