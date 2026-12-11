// Block-tree snapshots (plan §6.2): small documents and the tree the
// walker recovers from their frames and tags.

///|
fn tree(markup : String) -> String raise {
  let report = @doc.Document([@doc.Markup(markup)]).compile_paged(
    @doc.DocWorld::in_memory(),
  )
  guard report.errors.length() == 0 else {
    fail(report.errors.map(e => e.message).join(" | "))
  }
  let out = StringBuilder()
  for i, page in walk(report.unwrap()) {
    out.write_string("page \{i + 1}\n")
    dump(page.root, 1, out)
  }
  out.to_string()
}

///|
fn dump(block : Block, depth : Int32, out : StringBuilder) -> Unit {
  let text = StringBuilder()
  let flush = () => {
    let s = text.to_string()
    if s != "" {
      out.write_string("  ".repeat(depth) + "\"\{s}\"\n")
      text.reset()
    }
  }
  for child in block.children {
    match child {
      Sub(sub) => {
        flush()
        let more = if sub.continued { " (continued)" } else { "" }
        out.write_string("  ".repeat(depth) + kind_name(sub.kind) + more + "\n")
        dump(sub, depth + 1, out)
      }
      Leaf(Text(item)) => text.write_string(item.text)
      Leaf(Shape(_, _)) => {
        flush()
        out.write_string("  ".repeat(depth) + "<shape>\n")
      }
      Leaf(Image(_, _, _)) => {
        flush()
        out.write_string("  ".repeat(depth) + "<image>\n")
      }
      Leaf(Link(_, _)) => {
        flush()
        out.write_string("  ".repeat(depth) + "<link>\n")
      }
      Leaf(_) => ()
    }
  }
  flush()
}

///|
fn kind_name(kind : BlockKind) -> String {
  match kind {
    Root => "root"
    Detached(_) => "detached"
    Artifact(a) =>
      "artifact(" +
      (match a {
        Header => "header"
        Footer => "footer"
        Watermark => "watermark"
        Background => "background"
        PageNumber => "page-number"
        Pagination => "pagination"
        Hidden => "hidden"
        Other => "other"
      }) +
      ")"
    DocTitle => "title"
    Heading => "heading"
    Par => "par"
    List(Bullet) => "list"
    List(Numbered) => "enum"
    List(Terms) => "terms"
    List(Bibliography) => "bibliography"
    ItemLabel => "label"
    ItemBody => "body"
    TermLabel => "term"
    TermBody => "description"
    BibEntry => "bib-entry"
    Outline => "outline"
    OutlineEntry => "outline-entry"
    Figure => "figure"
    Caption => "caption"
    Image => "image"
    Equation => "equation"
    Table => "table"
    TableCell(false) => "cell"
    TableCell(true) => "cell(repeated)"
    Grid => "grid"
    GridCell(false) => "grid-cell"
    GridCell(true) => "grid-cell(repeated)"
    Quote => "quote"
    Code(true) => "raw-block"
    Code(false) => "raw"
    CodeLine => "raw-line"
    Footnote => "footnote"
    FootnoteEntry => "footnote-entry"
    Float => "float"
    Inline(Strong) => "strong"
    Inline(Emph) => "emph"
    Inline(Underline) => "underline"
    Inline(Overline) => "overline"
    Inline(Strike) => "strike"
    Inline(Highlight) => "highlight"
    Inline(Sub) => "sub"
    Inline(Super) => "super"
    Inline(Link) => "link"
  }
}

///|
test "headings and paragraphs" {
  inspect(
    tree(
      (
        #|= Intro
        #|Some *bold* text.
        #|
        #|Second paragraph.
      ),
    ),
    content=(
      #|page 1
      #|  heading
      #|    "Intro"
      #|  par
      #|    "Some "
      #|    strong
      #|      "bold"
      #|    " text."
      #|  par
      #|    "Second paragraph."
      #|
    ),
  )
}

///|
test "nested lists, enums and terms" {
  inspect(
    tree(
      (
        #|- One
        #|  - Inner
        #|- Two
        #|
        #|+ First
        #|+ Second
        #|
        #|/ Term: Description
      ),
    ),
    content=(
      #|page 1
      #|  list
      #|    label
      #|      "•"
      #|    body
      #|      par
      #|        "One"
      #|      list
      #|        label
      #|          "‣"
      #|        body
      #|          "Inner"
      #|    label
      #|      "•"
      #|    body
      #|      "Two"
      #|  enum
      #|    label
      #|      "1."
      #|    body
      #|      "First"
      #|    label
      #|      "2."
      #|    body
      #|      "Second"
      #|  terms
      #|    description
      #|      term
      #|        strong
      #|          "Term"
      #|      artifact(other)
      #|      "Description"
      #|
    ),
  )
}

///|
test "a table with a header and a span" {
  inspect(
    tree(
      (
        #|#table(
        #|  columns: 2,
        #|  table.header[A][B],
        #|  table.cell(colspan: 2)[Wide],
        #|  [c], [d],
        #|)
      ),
    ),
    content=(
      #|page 1
      #|  table
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    cell
      #|      "A"
      #|    cell
      #|      "B"
      #|    cell
      #|      "Wide"
      #|    cell
      #|      "c"
      #|    cell
      #|      "d"
      #|
    ),
  )
}

///|
test "figures, images, equations and raw" {
  inspect(
    tree(
      (
        #|#figure(rect(width: 10pt), caption: [A box])
        #|Inline $x^2$ and display:
        #|$ a + b $
        #|```rust
        #|fn main() {}
        #|```
      ),
    ),
    content=(
      #|page 1
      #|  figure
      #|    <shape>
      #|    caption
      #|      "Figure 1: A box"
      #|  par
      #|    "Inline "
      #|    equation
      #|      "𝑥2"
      #|    " and display:"
      #|  equation
      #|    "𝑎+𝑏"
      #|  raw-block
      #|    raw-line
      #|      "fn main() {}"
      #|
    ),
  )
}

///|
test "a paragraph broken across pages continues on the next page" {
  inspect(
    tree(
      (
        #|#set page(height: 60pt, width: 80pt, margin: 5pt)
        #|- #lorem(12)
      ),
    ),
    content=(
      #|page 1
      #|  list
      #|    label
      #|      "•"
      #|    body
      #|      "Lorem ipsum dolor sit amet, "
      #|page 2
      #|  list (continued)
      #|    body (continued)
      #|      "consectetur adipiscing elit, sed do "
      #|page 3
      #|  list (continued)
      #|    body (continued)
      #|      "eiusmod tempor."
      #|
    ),
  )
}

///|
test "footnotes and floats are detached where they are placed" {
  inspect(
    tree(
      (
        #|#set page(height: 200pt)
        #|Text#footnote[Note.] here.
        #|#place(top, float: true)[Floating]
      ),
    ),
    content=(
      #|page 1
      #|  par
      #|    "Text"
      #|    footnote
      #|      super
      #|        link
      #|          "1"
      #|          <link>
      #|    " here."
      #|  float
      #|    "Floating"
      #|  artifact(other)
      #|    <shape>
      #|  footnote (continued)
      #|    footnote-entry
      #|      super
      #|        link
      #|          "1"
      #|          <link>
      #|      "Note."
      #|
    ),
  )
}

///|
test "headers, footers and page numbers are artifacts" {
  inspect(
    tree(
      (
        #|#set page(height: 120pt, header: [Head], numbering: "1")
        #|Body
      ),
    ),
    content=(
      #|page 1
      #|  artifact(header)
      #|    "Head"
      #|  par
      #|    "Body"
      #|  artifact(footer)
      #|    "1"
      #|
    ),
  )
}

///|
test "a hidden heading keeps its tag, as touying titles do" {
  inspect(
    tree(
      (
        #|#place(hide[= Slide title])
        #|#text(size: 20pt)[Slide title]
      ),
    ),
    content=(
      #|page 1
      #|  artifact(hidden)
      #|    heading
      #|  par
      #|    "Slide title"
      #|
    ),
  )
}

///|
test "links and overlapping styled spans across a paragraph break" {
  inspect(
    tree(
      (
        #|#link("https://typst.app")[Typst] and
        #|#strong[bold
        #|
        #|across]
      ),
    ),
    content=(
      #|page 1
      #|  par
      #|    link
      #|      "Typst"
      #|      <link>
      #|    " and "
      #|    strong
      #|      "bold"
      #|  strong (continued)
      #|    par
      #|      "across"
      #|
    ),
  )
}

///|
test "untagged shapes stay in their block" {
  inspect(
    tree(
      (
        #|#rect(fill: red)[Boxed]
        #|#circle(radius: 5pt)
        #|#line(length: 10pt)
      ),
    ),
    content=(
      #|page 1
      #|  <shape>
      #|  "Boxed"
      #|  <shape>
      #|  <shape>
      #|
    ),
  )
}

///|
test "a table cell broken across pages resumes its open blocks" {
  inspect(
    tree(
      (
        #|#set page(height: 70pt, width: 120pt, margin: 5pt)
        #|#table(
        #|  columns: 2,
        #|  [A],
        #|  [- #lorem(8)],
        #|)
      ),
    ),
    content=(
      #|page 1
      #|  table
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    cell
      #|      "A"
      #|    cell
      #|      list
      #|        label
      #|          "•"
      #|        body
      #|          "Lorem ipsum dolor sit amet, "
      #|page 2
      #|  table (continued)
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    cell (continued)
      #|      list (continued)
      #|        body (continued)
      #|          "consectetur adipiscing elit."
      #|
    ),
  )
}

///|
test "a regex show rule inside a paragraph" {
  inspect(
    tree(
      (
        #|#show "abc": strong
        #|xx abc yy
      ),
    ),
    content=(
      #|page 1
      #|  par
      #|    "xx "
      #|    strong
      #|      "abc"
      #|    " yy"
      #|
    ),
  )
}

///|
test "a footnote inside strong text across a page break" {
  inspect(
    tree(
      (
        #|#set page(height: 60pt, width: 90pt, margin: 5pt)
        #|*Text#footnote[Note.] #lorem(16)*
      ),
    ),
    content=(
      #|page 1
      #|  par
      #|    strong
      #|      "Text"
      #|      footnote
      #|        super
      #|          link
      #|            "1"
      #|            <link>
      #|      " Lorem ipsum dolor sit "
      #|      artifact(other)
      #|        <shape>
      #|  footnote (continued)
      #|    footnote-entry
      #|      super
      #|        link
      #|          "1"
      #|          <link>
      #|      "Note."
      #|page 2
      #|  par (continued)
      #|    strong (continued)
      #|      "amet, consectetur adipiscing elit, sed do eiusmod "
      #|page 3
      #|  par (continued)
      #|    strong (continued)
      #|      "tempor incididunt ut labore et."
      #|
    ),
  )
}

///|
test "a float inside strong text in a list across a page break" {
  inspect(
    tree(
      (
        #|#set page(height: 60pt, width: 90pt, margin: 5pt)
        #|- *#lorem(10) #place(top, float: true)[F] #lorem(5)*
      ),
    ),
    content=(
      #|page 1
      #|  list
      #|    label
      #|      "•"
      #|    body
      #|      strong
      #|        par
      #|          "Lorem ipsum dolor sit amet, consectetur "
      #|page 2
      #|  list (continued)
      #|    body (continued)
      #|      strong (continued)
      #|        par (continued)
      #|          "adipiscing elit, sed do."
      #|  float (continued)
      #|    "F"
      #|page 3
      #|  list (continued)
      #|    body (continued)
      #|      strong (continued)
      #|        float
      #|        par
      #|          "Lorem ipsum dolor sit amet."
      #|
    ),
  )
}

///|
test "blocks inside strong text keep their structure" {
  inspect(
    tree(
      (
        #|*#grid(columns: 2, [a], [b])*
        #|
        #|*```
        #|x
        #|```*
        #|
        #|*a $x$ b*
      ),
    ),
    content=(
      #|page 1
      #|  strong
      #|    grid
      #|      grid-cell
      #|        "a"
      #|      grid-cell
      #|        "b"
      #|  strong
      #|    raw-block
      #|      raw-line
      #|        "x"
      #|  par
      #|    strong
      #|      "a "
      #|      equation
      #|        "𝑥"
      #|      " b"
      #|
    ),
  )
}

///|
test "a table inside strong text across pages" {
  inspect(
    tree(
      (
        #|#set page(height: 60pt, width: 90pt, margin: 5pt)
        #|*#table(columns: 1, lorem(8))*
      ),
    ),
    content=(
      #|page 1
      #|  strong
      #|    table
      #|      <shape>
      #|      <shape>
      #|      <shape>
      #|      <shape>
      #|      cell
      #|        "Lorem ipsum dolor sit amet, "
      #|page 2
      #|  strong (continued)
      #|    table (continued)
      #|      <shape>
      #|      <shape>
      #|      <shape>
      #|      <shape>
      #|      cell (continued)
      #|        "consectetur adipiscing elit."
      #|
    ),
  )
}

///|
test "a repeated table header is marked on later pages" {
  inspect(
    tree(
      (
        #|#set page(height: 60pt, width: 90pt, margin: 5pt)
        #|#table(columns: 1, table.header[H], [a], [b], [c], [d], [e])
      ),
    ),
    content=(
      #|page 1
      #|  table
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    cell
      #|      "H"
      #|    cell
      #|      "a"
      #|page 2
      #|  table (continued)
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    cell(repeated)
      #|      "H"
      #|    cell
      #|      "b"
      #|page 3
      #|  table (continued)
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    cell(repeated)
      #|      "H"
      #|    cell
      #|      "c"
      #|page 4
      #|  table (continued)
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    cell(repeated)
      #|      "H"
      #|    cell
      #|      "d"
      #|page 5
      #|  table (continued)
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    cell(repeated)
      #|      "H"
      #|    cell
      #|      "e"
      #|
    ),
  )
}

///|
test "page furniture stays apart from a paragraph across pages" {
  inspect(
    tree(
      (
        #|#set page(height: 70pt, width: 90pt, margin: 15pt, header: [H], numbering: "1")
        #|*#lorem(12)*
      ),
    ),
    content=(
      #|page 1
      #|  artifact(header)
      #|    "H"
      #|  par
      #|    strong
      #|      "Lorem ipsum dolor sit "
      #|  artifact(footer)
      #|    "1"
      #|page 2
      #|  par (continued)
      #|    strong (continued)
      #|      "amet, consectetur adipiscing "
      #|  artifact(header)
      #|    "H"
      #|  artifact(footer)
      #|    "2"
      #|page 3
      #|  par (continued)
      #|    strong (continued)
      #|      "elit, sed do eiusmod tempor."
      #|  artifact(header)
      #|    "H"
      #|  artifact(footer)
      #|    "3"
      #|
    ),
  )
}

///|
test "nested tables broken across pages" {
  inspect(
    tree(
      (
        #|#set page(height: 60pt, width: 110pt, margin: 5pt)
        #|#table(columns: 1, table(columns: 1, [- #lorem(10)]))
      ),
    ),
    content=(
      #|page 1
      #|  table
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    cell
      #|      table
      #|        <shape>
      #|        <shape>
      #|        <shape>
      #|        <shape>
      #|        cell
      #|          list
      #|            label
      #|              "•"
      #|            body
      #|              "Lorem ipsum dolor sit amet, "
      #|page 2
      #|  table (continued)
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    cell (continued)
      #|      table (continued)
      #|        <shape>
      #|        <shape>
      #|        <shape>
      #|        <shape>
      #|        cell (continued)
      #|          list (continued)
      #|            body (continued)
      #|              "consectetur "
      #|page 3
      #|  table (continued)
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    <shape>
      #|    cell (continued)
      #|      table (continued)
      #|        <shape>
      #|        <shape>
      #|        <shape>
      #|        <shape>
      #|        cell (continued)
      #|          list (continued)
      #|            body (continued)
      #|              "adipiscing elit, sed do."
      #|
    ),
  )
}

///|
test "a footnote entry broken across pages" {
  inspect(
    tree(
      (
        #|#set page(height: 70pt, width: 90pt, margin: 5pt)
        #|A#footnote[#lorem(20)]
      ),
    ),
    content=(
      #|page 1
      #|  par
      #|    "A"
      #|    footnote
      #|      super
      #|        link
      #|          "1"
      #|          <link>
      #|  artifact(other)
      #|    <shape>
      #|  footnote (continued)
      #|    footnote-entry
      #|      super
      #|        link
      #|          "1"
      #|          <link>
      #|      "Lorem ipsum dolor sit amet, consectetur "
      #|page 2
      #|  artifact(other)
      #|    <shape>
      #|  footnote (continued)
      #|    footnote-entry (continued)
      #|      "adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magnam aliquam quaerat."
      #|
    ),
  )
}
