#!/usr/bin/env bash
set -eu
ulimit -c 0
BINARYEN_CORES=1 moon build cli --target wasm --release
input=_build/wasm/release/build/cli/.cli.unoptimized.wasm
sha256sum "$input" "$(command -v moon-wasm-opt)"
file "$(command -v moon-wasm-opt)" || :
opt=(moon-wasm-opt "$input" -O2 --skip-pass=inlining-optimizing --skip-pass=coalesce-locals -g --enable-bulk-memory --enable-exception-handling --enable-multivalue --enable-nontrapping-float-to-int --enable-reference-types --enable-simd --enable-relaxed-simd --enable-threads -o _build/trial.wasm)
if ! command -v gdb; then
  sudo apt-get update -qq && sudo apt-get -o DPkg::Lock::Timeout=120 install -qq -y --no-install-recommends gdb >/dev/null
fi
gdb --batch -ex 'set print thread-events off' -ex run -ex 'bt 20' -ex 'x/i $pc' -ex 'info registers rsp' -ex 'p/x $_siginfo._sifields._sigfault.si_addr' -ex 'info proc mappings' --args "${opt[@]}"
