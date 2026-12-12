// The `typst` command: the command line interface of typst.mbt (upstream
// `typst-cli/src/main.rs`), in `internal/cli`.
// The same program as `cmd`, kept so that `moonx moonbitlang/typst/cli`
// and `moon run cli` go on working.

///|
async fn main {
  @platform.exit(@typst_cli.run())
}
