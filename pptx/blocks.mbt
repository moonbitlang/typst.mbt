// The block tree: the structure the walker recovers from frames and tags
// (plan §3.1). It names every kind of block the export maps, including
// those whose emitters come in later phases; until then the plan stage
// degrades them (plan §0.1).

///|
/// A node of the block tree.
///
/// A block that continues on the next page (a paragraph, a list or a table
/// broken across pages) appears in the tree of each page, with the same
/// location; the later parts are continuations.
///
/// Inline blocks (`Inline`) are transparent: when formatting spans a
/// paragraph break, a `strong` block holds the paragraphs it spans.
priv struct Block {
  kind : BlockKind
  /// The element whose tags delimit the block; `None` for the page root and
  /// for detached content. Later stages read its fields through typed views
  /// (`@library.HeadingElem::of`).
  elem : @library.Content?
  /// Whether the block continues one on an earlier page or one that an
  /// overlapping end tag closed.
  continued : Bool
  children : Array[Child]
}

///|
priv enum Child {
  Sub(Block)
  /// A text, shape, image or link frame item.
  Leaf(@library.FrameItem)
}

///|
priv enum BlockKind {
  /// The page.
  Root
  /// Content placed here whose logical parent is elsewhere: a float, a
  /// footnote entry or the rest of a table cell broken across pages, with
  /// the location of that parent. The walker resolves it into the parent
  /// when it can (see `Walker::attach`).
  Detached(@library.Location)
  /// Content that is not part of the document's text: headers, footers,
  /// page numbers, hidden content.
  Artifact(ArtifactKind)
  /// The document title (`title()`).
  DocTitle
  Heading
  Par
  List(ListKind)
  /// The marker or number of a list or enum item.
  ItemLabel
  /// The body of a list or enum item.
  ItemBody
  /// The term of a terms item.
  TermLabel
  /// The description of a terms item, including its term.
  TermBody
  BibEntry
  Outline
  OutlineEntry
  Figure
  Caption
  Image
  Equation
  Table
  /// A table cell; `true` for a repeated header or footer cell, which a
  /// slide shows again.
  TableCell(Bool)
  Grid
  /// A grid cell; `true` for a repeated header or footer cell.
  GridCell(Bool)
  Quote
  /// Raw text; `true` if it is a block.
  Code(Bool)
  CodeLine
  /// A footnote reference in the text.
  Footnote
  FootnoteEntry
  /// A floating `place`.
  Float
  /// Inline formatting and links. Their visible effect is in the text
  /// items; the export needs them to tell decorations from shapes and to
  /// put links on runs.
  Inline(InlineKind)
}

///|
priv enum ArtifactKind {
  Header
  Footer
  Watermark
  /// The page's `background` (or `foreground`, when tagged).
  Background
  PageNumber
  /// Other pagination artifacts: line numbers, repeated content.
  Pagination
  /// Content hidden with `hide`.
  Hidden
  Other
}

///|
priv enum ListKind {
  Bullet
  Numbered
  Terms
  Bibliography
}

///|
priv enum InlineKind {
  Strong
  Emph
  Underline
  Overline
  Strike
  Highlight
  Sub
  Super
  Link
}

///|
fn Block::new(kind : BlockKind, elem : @library.Content?) -> Block {
  { kind, elem, continued: false, children: [], }
}

///|
/// The span of the block's element, or detached.
fn Block::span(self : Block) -> @syntax.Span {
  match self.elem {
    Some(elem) => elem.span()
    None => @syntax.Span::detached()
  }
}

///|
/// An empty copy of the block, for its continuation on another page or
/// after an overlapping tag closed it.
fn Block::continuation(self : Block) -> Block {
  { kind: self.kind, elem: self.elem, continued: true, children: [], }
}
