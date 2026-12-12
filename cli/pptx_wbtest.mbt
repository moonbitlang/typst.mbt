// The PPTX output format, which is this port's own.

///|
/// The format and output path that `typst compile <argv>` would export to.
fn export_target(argv : Array[String]) -> String {
  try parse_args(["compile", ..argv]) catch {
    Usage(msg, _) => "usage error: \{msg}"
    Invalid(msg) => "invalid: \{msg}"
    _ => "other error"
  } noraise {
    { command: Compile(args), .. } =>
      try CompileConfig::new(args) catch {
        _ => "config error"
      } noraise {
        config => {
          let format = match config.output_format {
            Pptx => "pptx"
            Pdf => "pdf"
            _ => "other"
          }
          let output = match config.output {
            Path(path) => path
            Stdout => "-"
          }
          "\{format} \{output}"
        }
      }
    _ => "not compile"
  }
}

///|
test "pptx is an output format, from the extension or --format" {
  inspect(export_target(["talk.typ", "talk.pptx"]), content="pptx talk.pptx")
  inspect(export_target(["talk.typ", "talk.PPTX"]), content="pptx talk.PPTX")
  inspect(export_target(["-f", "pptx", "talk.typ"]), content="pptx talk.pptx")
  // Binary output on stdout, where the platform allows it.
  let stdout = export_target(["--format=pptx", "talk.typ", "-"])
  if @platform.supports_binary_stdout() {
    inspect(stdout, content="pptx -")
  } else {
    inspect(stdout, content="config error")
  }
  inspect(
    export_target(["--format=pptx", "talk.typ", "deck.bin"]),
    content="pptx deck.bin",
  )
  inspect(export_target(["talk.typ"]), content="pdf talk.pdf")
}

///|
test "the help lists pptx among the formats" {
  let help = help_text("compile", true).unwrap()
  inspect(
    help.contains("[possible values: pdf, png, svg, pptx, html, bundle]"),
    content="true",
  )
  // `help_gen.mbt` stays upstream's.
  inspect(
    help_texts[:].iter().any(entry => entry.2.contains("pptx")),
    content="false",
  )
}
