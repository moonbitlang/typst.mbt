// Port of `moxcms::err`.

///|
#derive(Eq, Debug)
pub(all) struct MalformedSize {
  size : Int32
  expected : Int32
}

///|
#derive(Eq, Debug)
pub(all) suberror CmsError {
  LaneSizeMismatch
  LaneMultipleOfChannels
  InvalidProfile
  InvalidTrcCurve
  InvalidCicp
  CurveLutIsTooLarge
  ParametricCurveZeroDivision
  InvalidRenderingIntent
  DivisionByZero
  UnsupportedColorPrimaries(Int32)
  UnsupportedTrc(Int32)
  InvalidLayout
  UnsupportedProfileConnection
  BuildTransferFunction
  UnsupportedChannelConfiguration
  UnknownTag(UInt32)
  UnknownTagTypeDefinition(UInt32)
  UnsupportedLutRenderingIntent(RenderingIntent)
  InvalidAtoBLut
  OverflowingError
  LUTTablesInvalidKind
  MalformedClut(MalformedSize)
  MalformedCurveLutTable(MalformedSize)
  InvalidInksCountForProfile
  MalformedTrcCurve(String)
  OutOfMemory(Int32)
  IncorrectlyFormedLut(String)
}

///|
pub impl Show for CmsError with fn output(self, logger) {
  let s = match self {
    LaneSizeMismatch => "Lanes length must match"
    LaneMultipleOfChannels =>
      "Lane length must not be multiple of channel count"
    InvalidProfile => "Invalid ICC profile"
    InvalidCicp => "Invalid Code Independent point (CICP) in ICC profile"
    InvalidTrcCurve => "Invalid TRC curve"
    CurveLutIsTooLarge => "Curve Lut is too large"
    ParametricCurveZeroDivision =>
      "Parametric Curve definition causes division by zero"
    InvalidRenderingIntent => "Invalid rendering intent"
    DivisionByZero => "Division by zero"
    UnsupportedColorPrimaries(value) => "Unsupported color primaries, \{value}"
    UnsupportedTrc(value) => "Unsupported TRC \{value}"
    InvalidLayout => "Invalid layout"
    UnsupportedProfileConnection => "Unsupported profile connection"
    BuildTransferFunction => "Can't reconstruct transfer function"
    UnsupportedChannelConfiguration => "Can't reconstruct channel configuration"
    UnknownTag(t) => "Unknown tag: \{t}"
    UnknownTagTypeDefinition(t) => "Unknown tag type definition: \{t}"
    UnsupportedLutRenderingIntent(intent) =>
      "Can't find LUT for rendering intent: \{intent}"
    InvalidAtoBLut => "Invalid A to B Lut"
    OverflowingError => "Overflowing was happen, that is not allowed"
    LUTTablesInvalidKind => "All LUT curves must have same kind"
    MalformedClut(size) =>
      "Invalid CLUT size: MalformedSize { size: \{size.size}, expected: \{size.expected} }"
    MalformedCurveLutTable(size) =>
      "Malformed curve LUT size: MalformedSize { size: \{size.size}, expected: \{size.expected} }"
    InvalidInksCountForProfile => "Invalid inks count for profile was provided"
    MalformedTrcCurve(str) => str
    OutOfMemory(capacity) =>
      "There is no enough memory to allocate \{capacity} bytes"
    IncorrectlyFormedLut(str) => str
  }
  logger.write_string(s)
}
