// What the export reports: each kind of loss once, at the first element
// with a location that has it (plan §0.1).

///|
priv struct Warnings {
  /// The warnings in the order they were first reported.
  list : Array[Warning]
  /// The index of each message in `list`.
  seen : Map[String, Int32]
}

///|
priv struct Warning {
  mut span : @syntax.Span
  message : String
  hint : String?
}

///|
fn Warnings::new() -> Warnings {
  { list: [], seen: Map([]), }
}

///|
/// Report a warning unless it was reported before. A later report with a
/// location gives one that had none its span.
fn Warnings::once(
  self : Warnings,
  span : @syntax.Span,
  message : String,
  hint? : String,
) -> Unit {
  match self.seen.get(message) {
    None => {
      self.seen[message] = self.list.length()
      self.list.push({ span, message, hint, })
    }
    Some(i) =>
      if self.list[i].span.is_detached() && !span.is_detached() {
        self.list[i].span = span
      }
  }
}

///|
fn Warnings::diagnostics(self : Warnings) -> Array[@library.SourceDiagnostic] {
  self.list.map(w => {
    let diag = @library.SourceDiagnostic::warning_at(w.span, w.message)
    match w.hint {
      Some(hint) => diag.with_hint(hint)
      None => diag
    }
  })
}
