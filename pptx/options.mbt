///|
/// Settings for PPTX export.
///
/// Build them with `PptxOptions::new`. New settings are added there as
/// labelled optional arguments, and the fields are private, so existing
/// callers keep compiling as settings are added or change shape.
pub struct PptxOptions {
  /// Report everything the export cannot carry natively as an error
  /// instead of a warning.
  priv strict : Bool
  /// The creation time of the deck, used when `set document(date: ..)` is
  /// `auto`. Without it, an `auto` date is not written, so the same
  /// document always gives the same bytes.
  priv timestamp : Timestamp?
  /// Whether the subslides of a logical slide become one slide on which
  /// their steps appear on clicks.
  priv merge_subslides : Bool
  /// The pages to export, numbered from 1; `None` for all.
  priv pages : @library.PageRanges?
}

///|
/// Settings for PPTX export.
///
/// - `strict`: report everything the export cannot carry natively as an
///   error instead of a warning.
/// - `timestamp`: the creation time, used when the document's date is
///   `auto`.
/// - `merge_subslides`: make the pages of one logical slide (the
///   subslides that `#pause` and `#uncover` make in touying or polylux)
///   one slide, on which each step's shapes and paragraphs appear on a
///   click. Steps that change, move or hide what an earlier step showed
///   stay one slide each.
/// - `pages`: export only these pages, as `--pages` does for PDF. A link
///   to a page that is not exported goes nowhere.
pub fn PptxOptions::new(
  strict~ : Bool = false,
  timestamp? : Timestamp,
  merge_subslides~ : Bool = false,
  pages? : @library.PageRanges,
) -> PptxOptions {
  { strict, timestamp, merge_subslides, pages, }
}

///|
/// The default settings: warnings stay warnings and no timestamp.
pub fn PptxOptions::default() -> PptxOptions {
  PptxOptions::new()
}

///|
/// A point in time with its offset from UTC.
pub struct Timestamp {
  priv datetime : @library.Datetime
  /// Minutes east of UTC.
  priv offset : Int32
}

///|
/// A timestamp in UTC.
pub fn Timestamp::new_utc(datetime : @library.Datetime) -> Timestamp {
  { datetime, offset: 0, }
}

///|
/// A timestamp in a local time zone, `whole_minute_offset` minutes east of
/// UTC. `None` if the offset is a day or more.
pub fn Timestamp::new_local(
  datetime : @library.Datetime,
  whole_minute_offset : Int32,
) -> Timestamp? {
  guard whole_minute_offset.abs() < 24 * 60 else { None }
  Some({ datetime, offset: whole_minute_offset, })
}
