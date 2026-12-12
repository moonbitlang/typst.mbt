// Fonts as PowerPoint names and measures them.

///|
/// A font face as a run selects it.
///
/// PowerPoint, like GDI, groups faces by their legacy family name (name ID
/// 1) and picks one with the bold and italic flags, so a static "Inter
/// SemiBold" is the family "Inter SemiBold" with neither flag.
priv struct Face {
  family : String
  bold : Bool
  italic : Bool
  /// The cap height, in em.
  cap_height : Double
  /// The instance's weight from its variations, for a variable font not at
  /// one of the weights its flags can show.
  odd_weight : Bool
}

///|
fn face_of(font : @library.FontInstance) -> Face {
  let info = font.font().info()
  let metrics = font.metrics()
  let (family, bold, italic) = match font.ttf() {
    Some(ttf) =>
      (
        @library.find_name(ttf, @otf.name_id_family).unwrap_or(info.family),
        ttf.is_bold(),
        ttf.is_italic(),
      )
    None =>
      (
        info.family,
        info.variant.weight.to_number() >= 600,
        !(info.variant.style is Normal),
      )
  }
  // A variable font's legacy name names its default instance; the weight
  // axis gives the instance's weight.
  let mut bold = bold
  let mut odd_weight = false
  let @library.FontVariations(variations) = font.variations()
  for variation in variations {
    let (@library.OpenTypeTag(tag), value) = variation
    if tag == "wght" {
      let weight = value.get().to_double()
      bold = weight >= 600.0
      odd_weight = weight != 400.0 && weight != 700.0
    }
  }
  { family, bold, italic, cap_height: metrics.cap_height.get(), odd_weight, }
}
