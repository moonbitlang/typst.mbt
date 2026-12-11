// Stage 3: the slide model as a PPTX file, through office.mbt.

///|
fn emit(plan : DeckPlan) -> Bytes raise @presentation.PptxError {
  let deck = @presentation.Presentation::new()
  deck.set_slide_size_mut(Custom(Emu(plan.width), Emu(plan.height)))
  if plan.master_background is Some(fill) {
    deck.set_master_background_mut(0, background(fill))
  }
  // Create every slide before filling any, so that links to later slides
  // resolve (§3.5).
  add_slides(deck, plan.slides)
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
    let shapes = slide.shapes.mapi((j, shape) => {
      match shape {
        TextBox(text) => text_box(text, first_id + j, plan.fonts)
      }
    })
    deck.update_slide_mut(i, {
      ..current,
      background: slide.background.map(background),
      shapes: [..current.shapes, ..shapes],
    })
  }
  deck.set_core_properties_mut(core_properties(plan.properties))
  Bytes::from_array(deck.save())
}

///|
/// Add the slides, each on its layout, a run of slides on one layout at a
/// time. Layout 0 of the default template is "Blank"; office.mbt adds the
/// others with a first slide on them.
fn add_slides(
  deck : @presentation.Presentation,
  slides : Array[SlidePlan],
) -> Unit raise @presentation.PptxError {
  let mut start = 0
  while start < slides.length() {
    let layout = slides[start].layout
    let mut end = start + 1
    while end < slides.length() && slides[end].layout == layout {
      end += 1
    }
    let (kind, added) : (@slide_master.SlideLayoutType, Int32) = match layout {
      Blank => (Blank, 0)
      TitleOnly => {
        ignore(deck.add_title_only_slide_mut())
        (TitleOnly, 1)
      }
      TitleSlide => {
        ignore(deck.add_title_slide_mut())
        (Title, 1)
      }
    }
    if end - start > added {
      ignore(deck.add_slides_mut(layout_index(deck, kind), end - start - added))
    }
    start = end
  }
}

///|
/// The index of the deck's layout of a type.
fn layout_index(
  deck : @presentation.Presentation,
  kind : @slide_master.SlideLayoutType,
) -> Int32 raise @presentation.PptxError {
  guard deck.slide_layouts().search_by(l => l.layout_type == kind)
    is Some(index) else {
    raise @presentation.PptxError::Malformed("no layout of the slide's type")
  }
  index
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
/// its lines are where the plan put them; or a placeholder of the slide's
/// layout, which sets everything the layout would, so that it looks the
/// same whatever the layout and master hold.
fn text_box(
  plan : TextBoxPlan,
  id : Int32,
  fonts : ThemeFonts?,
) -> @slide.Shape {
  let box = @slide.AutoShape::textbox(
    id~,
    name="TextBox \{id - 1}",
    x=Emu(plan.x),
    y=Emu(plan.y),
    cx=Emu(plan.w),
    cy=Emu(plan.h),
    "",
  )
  let shape = match plan.placeholder {
    None => box
    Some(placeholder) => {
      let (name, kind) = match placeholder {
        Title => ("Title", "title")
        CenterTitle => ("Title", "ctrTitle")
      }
      {
        ..box,
        name: "\{name} \{id - 1}",
        placeholder: Some({ ph_type: kind, idx: 0, }),
        // The layout's: a placeholder is not a text box (`txBox`).
        geometry: None,
        extension: [],
      }
    }
  }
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
      paragraphs: plan.paragraphs.map(par => {
        paragraph(par, fonts, placeholder=plan.placeholder is Some(_))
      }),
      extension: [],
    }),
  })
}

///|
fn paragraph(
  plan : ParPlan,
  fonts : ThemeFonts?,
  placeholder~ : Bool,
) -> @slide.Paragraph {
  let run = (style : RunStyle) => run_properties(style, fonts, full=placeholder)
  let content : Array[@slide.ParagraphContent] = plan.pieces.map(piece => {
    match piece {
      Run(text, style) =>
        RunContent({ properties: run(style), text, extension: [], })
      LineBreak(style) => Break(run(style))
    }
  })
  let last = match plan.pieces.last() {
    Some(Run(_, style) | LineBreak(style)) => Some(run(style))
    None => None
  }
  // A list's levels have margins of their own in the master's styles.
  let indents = placeholder || plan.marker is Some(_)
  let marker = match plan.marker {
    None if placeholder => Some(NoMarker)
    marker => marker
  }
  {
    properties: {
      ..marker_properties(marker),
      alignment: match plan.align {
        Left => set(false, AlignLeft, AlignLeft, full=placeholder)
        Center => Some(AlignCenter)
        Right => Some(AlignRight)
        Justify => Some(AlignJustify)
      },
      margin_left: set(
        plan.margin != 0L,
        Emu(plan.margin),
        Emu(0L),
        full=indents,
      ),
      indent: set(plan.indent != 0L, Emu(plan.indent), Emu(0L), full=indents),
      // DrawingML's limit; planning splits paragraphs before their lines
      // are that far apart.
      line_spacing: Some(Points(Pt(@cmp.minimum(1584.0, plan.line_spacing)))),
      space_before: set(
        plan.space_before != 0.0,
        Points(Pt(plan.space_before)),
        Points(Pt(0.0)),
        full=placeholder,
      ),
      rtl: set(plan.rtl, true, false, full=placeholder),
      level: plan.level,
    },
    content,
    end_run_properties: last,
    extension: [],
  }
}

///|
/// The bullet properties of a paragraph's marker.
fn marker_properties(marker : Marker?) -> @slide.ParagraphProperties {
  let none = @slide.ParagraphProperties::default()
  let styled = (bullet : @slide.Bullet, style : MarkerStyle) => {
    ..none,
    bullet: Some(bullet),
    bullet_font: style.font.map(typeface => {
      @slide.BulletFont::BulletFontTypeface({
        typeface,
        panose: None,
        pitch_family: None,
        charset: None,
      })
    }),
    bullet_size: style.size.map(size => {
      @slide.BulletSize::BulletSizePercent(Percentage(size))
    }),
    bullet_color: style.color.map(color => {
      @slide.BulletColor::BulletColorOf(color_of(color))
    }),
  }
  match marker {
    None => none
    Some(NoMarker) => { ..none, bullet: Some(BulNone), }
    Some(Bullet(mark, style)) => styled(Char(mark), style)
    Some(Number(scheme, start, style)) =>
      styled(AutoNum(auto_number(scheme), start), style)
  }
}

///|
fn auto_number(scheme : NumberScheme) -> @slide.AutoNumType {
  match scheme {
    ArabicPlain => ArabicPlain
    ArabicPeriod => ArabicPeriod
    ArabicParenR => ArabicParenR
    ArabicParenBoth => ArabicParenBoth
    AlphaLcPeriod => AlphaLcPeriod
    AlphaLcParenR => AlphaLcParenR
    AlphaLcParenBoth => AlphaLcParenBoth
    AlphaUcPeriod => AlphaUcPeriod
    AlphaUcParenR => AlphaUcParenR
    AlphaUcParenBoth => AlphaUcParenBoth
    RomanLcPeriod => RomanLcPeriod
    RomanLcParenR => RomanLcParenR
    RomanLcParenBoth => RomanLcParenBoth
    RomanUcPeriod => RomanUcPeriod
    RomanUcParenR => RomanUcParenR
    RomanUcParenBoth => RomanUcParenBoth
    CircledPlain => CircleNumDbPlain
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
  full~ : Bool,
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
    character_spacing: set(
      style.tracking != 0.0,
      Pt(style.tracking),
      Pt(0.0),
      full~,
    ),
    bold: set(style.bold, true, false, full~),
    italic: set(style.italic, true, false, full~),
    underline: set(style.underline, UlSingle, UlNone, full~),
    strikethrough: set(style.strike, StSingle, StNoStrike, full~),
    caps: set(false, CapsAll, CapsNone, full~),
    baseline: set(
      style.baseline != 0,
      Percentage(style.baseline.to_double()),
      Percentage(0.0),
      full~,
    ),
    latin: Some(latin),
    east_asian: Some(ea),
    complex_script: Some(cs),
    fill: Some(SolidFill(color_of(style.color))),
    highlight: style.highlight.map(c => color_of(over_white(c))),
  }
}

///|
/// A property's value: `value` where `differs`, else `default` if the
/// shape sets every property (a placeholder, which would otherwise take its
/// layout's and master's), else nothing.
fn[T] set(differs : Bool, value : T, default : T, full~ : Bool) -> T? {
  if differs {
    Some(value)
  } else if full {
    Some(default)
  } else {
    None
  }
}
