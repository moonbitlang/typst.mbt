// Stage 1: what each page holds.
//
// Phase 2 of the plan (§3.1) recovers the block tree here. Until then the
// walker records the page geometry and background and reports the content
// that the export does not carry yet, once per kind.

///|
/// One page as the later stages see it.
priv struct PageModel {
  /// The size of the page frame, without bleed.
  size : @library.Size
  /// The page background, `None` when it is transparent or `auto`.
  fill : @library.Paint?
}

///|
/// Content kinds that the export does not carry yet.
#derive(Eq, Hash)
priv enum Pending {
  PendingText
  PendingShape
  PendingImage
}

///|
fn Pending::message(self : Pending) -> String {
  match self {
    PendingText => "PPTX export does not support text yet"
    PendingShape => "PPTX export does not support shapes yet"
    PendingImage => "PPTX export does not support images yet"
  }
}

///|
fn walk(
  document : @layout.PagedDocument,
  warnings : Array[@library.SourceDiagnostic],
) -> Array[PageModel] {
  let pending : Map[Pending, @syntax.Span] = Map([])
  let pages = []
  for page in document.pages() {
    pages.push({ size: page.frame.size(), fill: page.fill_or_transparent(), })
    find_pending(page.frame, pending)
  }
  // `Map` iterates in insertion order: the first kind met comes first.
  for kind, span in pending {
    warnings.push(@library.SourceDiagnostic::warning_at(span, kind.message()))
  }
  pages
}

///|
/// Record the first located span of each content kind the export skips,
/// or a detached one when none has a location.
fn find_pending(
  frame : @library.Frame,
  pending : Map[Pending, @syntax.Span],
) -> Unit {
  for entry in frame.items() {
    match entry.1 {
      Group(group) => find_pending(group.frame, pending)
      Text(text) => {
        let span = if text.glyphs.length() > 0 {
          text.glyphs[0].span
        } else {
          @syntax.Span::detached()
        }
        note_pending(pending, PendingText, span)
      }
      Shape(_, span) => note_pending(pending, PendingShape, span)
      Image(_, _, span) => note_pending(pending, PendingImage, span)
      // Links need text to sit on; text already warns.
      Link(_, _) | Tag(_) => ()
    }
  }
}

///|
fn note_pending(
  pending : Map[Pending, @syntax.Span],
  kind : Pending,
  span : @syntax.Span,
) -> Unit {
  match pending.get(kind) {
    None => pending[kind] = span
    Some(old) if old.is_detached() && !span.is_detached() =>
      pending[kind] = span
    Some(_) => ()
  }
}
