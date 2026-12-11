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
  for i, slide in plan.slides {
    if slide.background is Some(fill) {
      deck.update_slide_mut(i, {
        ..deck.slide_at(i),
        background: Some(background(fill)),
      })
    }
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
