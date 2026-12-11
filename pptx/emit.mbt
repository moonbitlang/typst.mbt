// Stage 3: the slide model as a PPTX file, through office.mbt.

///|
fn emit(plan : DeckPlan) -> Bytes raise @presentation.PptxError {
  let deck = @presentation.Presentation::new()
  deck.set_slide_size_mut(Custom(Emu(plan.width), Emu(plan.height)))
  if plan.master_background is Some(fill) {
    deck.set_master_background_mut(0, background(fill))
  }
  // Create every slide before filling any, so that links to later slides
  // resolve (§3.5). Layout 0 of the default template is "Blank".
  let _ = deck.add_slides_mut(0, plan.slides.length())
  if plan.fonts is Some(fonts) {
    deck.set_theme_fonts_mut(
      major=@theme.FontCollection::of_typefaces(
        fonts.major,
        ea=fonts.major,
        cs=fonts.major,
      ),
      minor=@theme.FontCollection::of_typefaces(
        fonts.minor,
        ea=fonts.minor,
        cs=fonts.minor,
      ),
    )
  }
  for i, slide in plan.slides {
    let current = deck.slide_at(i)
    let first_id = current.next_shape_id()
    let texts = slide.texts.mapi((j, text) => {
      text_box(text, first_id + j, plan.fonts)
    })
    deck.update_slide_mut(i, {
      ..current,
      background: slide.background.map(background),
      shapes: [..current.shapes, ..texts],
    })
  }
  deck.set_core_properties_mut(core_properties(plan.properties))
  Bytes::from_array(deck.save())
}

///|
fn background(fill : FillPlan) -> @slide.Background {
  Properties(@slide.BackgroundProperties::of_fill(fill_of(fill)))
}

///|
fn fill_of(fill : FillPlan) -> @oxml.Fill {
  match fill {
    SolidPlan(color) => SolidFill(color_of(color))
  }
}

///|
fn color_of(color : Rgba) -> @oxml.Color {
  let rgb = @oxml.Color::srgb(@units.RgbColor::new(color.r, color.g, color.b))
  if color.a == 255 {
    rgb
  } else {
    rgb.with_alpha(Percentage(color.a.to_double() * 100.0 / 255.0))
  }
}

///|
/// A translucent colour as it shows on white. PowerPoint draws a highlight
/// opaque, whatever its alpha, and Typst's default one is translucent.
fn over_white(color : Rgba) -> Rgba {
  let mix = (c : Int32) => {
    (255.0 - (255 - c).to_double() * color.a.to_double() / 255.0)
    .round()
    .to_int()
  }
  { r: mix(color.r), g: mix(color.g), b: mix(color.b), a: 255, }
}

///|
fn core_properties(properties : PropertiesPlan) -> @presentation.CoreProperties {
  let mut core = @presentation.CoreProperties::new()
  if properties.title is Some(title) {
    core = core.with_title(title)
  }
  if properties.creator is Some(creator) {
    core = core.with_creator(creator).with_last_modified_by(creator)
  }
  if properties.description is Some(description) {
    core = core.with_description(description)
  }
  if properties.keywords is Some(keywords) {
    core = core.with_keywords(keywords)
  }
  if properties.created is Some(created) {
    core = core.with_created(created).with_modified(created)
  }
  core
}

///|
/// A text box as PowerPoint makes one, without insets or autofit, so that
/// its lines are where the plan put them.
fn text_box(
  plan : TextBoxPlan,
  id : Int32,
  fonts : ThemeFonts?,
) -> @slide.Shape {
  let shape = @slide.AutoShape::textbox(
    id~,
    name="TextBox \{id - 1}",
    x=Emu(plan.x),
    y=Emu(plan.y),
    cx=Emu(plan.w),
    cy=Emu(plan.h),
    "",
  )
  let properties = @slide.BodyProperties::default()
    .with_wrap(if plan.wrap { WrapSquare } else { WrapNone })
    .with_insets(left=Emu(0), top=Emu(0), right=Emu(0), bottom=Emu(0))
    .with_anchor(AnchorTop)
    .with_auto_fit(NoAutoFit)
  AutoShape({
    ..shape,
    transform: if plan.rotation == 0.0 {
      shape.transform
    } else {
      shape.transform.map(t => t.with_rotation(Angle(plan.rotation)))
    },
    text_body: Some({
      body_properties: Some(properties),
      list_style: None,
      paragraphs: plan.paragraphs.map(par => paragraph(par, fonts)),
      extension: [],
    }),
  })
}

///|
fn paragraph(plan : ParPlan, fonts : ThemeFonts?) -> @slide.Paragraph {
  let content : Array[@slide.ParagraphContent] = plan.pieces.map(piece => {
    match piece {
      Run(text, style) =>
        RunContent({
          properties: run_properties(style, fonts),
          text,
          extension: [],
        })
      LineBreak(style) => Break(run_properties(style, fonts))
    }
  })
  let last = match plan.pieces.last() {
    Some(Run(_, style) | LineBreak(style)) => Some(run_properties(style, fonts))
    None => None
  }
  {
    properties: {
      ..@slide.ParagraphProperties::default(),
      alignment: match plan.align {
        Left => None
        Center => Some(AlignCenter)
        Right => Some(AlignRight)
        Justify => Some(AlignJustify)
      },
      margin_left: if plan.margin == 0L {
        None
      } else {
        Some(Emu(plan.margin))
      },
      indent: if plan.indent == 0L {
        None
      } else {
        Some(Emu(plan.indent))
      },
      // DrawingML's limit; planning splits paragraphs before their lines
      // are that far apart.
      line_spacing: Some(Points(Pt(@cmp.minimum(1584.0, plan.line_spacing)))),
      space_before: if plan.space_before == 0.0 {
        None
      } else {
        Some(Points(Pt(plan.space_before)))
      },
      rtl: if plan.rtl {
        Some(true)
      } else {
        None
      },
    },
    content,
    end_run_properties: last,
    extension: [],
  }
}

///|
/// A run's properties. A run in a theme font refers to the theme (`+mn-lt`
/// for the body font, `+mj-lt` for the heading font), so that changing the
/// theme's fonts restyles it. The font is set for all three scripts: Typst
/// drew every character of the run with it.
fn run_properties(
  style : RunStyle,
  fonts : ThemeFonts?,
) -> @slide.RunProperties {
  let (latin, ea, cs) = match fonts {
    Some(fonts) if fonts.minor == style.font => ("+mn-lt", "+mn-ea", "+mn-cs")
    Some(fonts) if fonts.major == style.font => ("+mj-lt", "+mj-ea", "+mj-cs")
    _ => (style.font, style.font, style.font)
  }
  {
    ..@slide.RunProperties::default(),
    lang: style.lang,
    // PowerPoint's sizes go from 1 to 4000 points.
    font_size: Some(Pt(@cmp.maximum(1.0, @cmp.minimum(4000.0, style.size)))),
    // Typst kerns text of every size. Without a size set here, viewers
    // differ: PowerPoint's own text kerns from 12pt only.
    kerning: Some(Pt(1.0)),
    character_spacing: if style.tracking != 0.0 {
      Some(Pt(style.tracking))
    } else {
      None
    },
    bold: if style.bold {
      Some(true)
    } else {
      None
    },
    italic: if style.italic {
      Some(true)
    } else {
      None
    },
    underline: if style.underline {
      Some(UlSingle)
    } else {
      None
    },
    strikethrough: if style.strike {
      Some(StSingle)
    } else {
      None
    },
    baseline: if style.baseline == 0 {
      None
    } else {
      Some(Percentage(style.baseline.to_double()))
    },
    latin: Some(latin),
    east_asian: Some(ea),
    complex_script: Some(cs),
    fill: Some(SolidFill(color_of(style.color))),
    highlight: style.highlight.map(c => color_of(over_white(c))),
  }
}
