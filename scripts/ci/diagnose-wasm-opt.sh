#!/usr/bin/env bash
set -eu
uname -a
head -3 /etc/os-release
moon version --all
moon-wasm-opt --version
sha256sum "$(command -v moon-wasm-opt)"
nproc
ulimit -a
for f in /sys/fs/cgroup/{memory.max,cpu.max,memory.events}; do if test -f "$f"; then echo "$f"; head "$f"; fi; done
ulimit -c 0
if moon build cli --target wasm --release; then echo 'BUILD OK'; else echo 'BUILD FAILED'; fi
input=_build/wasm/release/build/cli/.cli.unoptimized.wasm
sha256sum "$input"
opt=(moon-wasm-opt "$input" -O2 --skip-pass=inlining-optimizing --skip-pass=coalesce-locals -g --enable-bulk-memory --enable-exception-handling --enable-multivalue --enable-nontrapping-float-to-int --enable-reference-types --enable-simd --enable-relaxed-simd --enable-threads -o _build/trial.wasm)
trial() (
  echo "trial stack=$1 cores=$2"
  ulimit -Ss "$1" || exit 2
  if [ "$2" != auto ]; then export BINARYEN_CORES="$2"; fi
  if time "${opt[@]}"; then sha256sum _build/trial.wasm; else echo "exit=$?"; return 1; fi
)
base=$(ulimit -Ss)
if ! trial "$base" auto; then
  trial 65536 auto || :
  trial "$base" 1 || :
  trial "$base" auto || :
  if ! command -v gdb; then
    sudo=(); if [ "$(id -u)" != 0 ]; then sudo=(sudo); fi
    "${sudo[@]}" apt-get update -qq && "${sudo[@]}" apt-get -o DPkg::Lock::Timeout=120 install -qq -y --no-install-recommends gdb >/dev/null || exit 1
  fi
  gdb --batch -ex 'set print thread-events off' -ex run -ex 'bt 15' -ex 'info registers rsp' -ex 'info proc mappings' --args "${opt[@]}" | grep -E 'SIG|^#|rsp|stack|moon-wasm-opt|exited normally' | head -45
else
  trial 4096 auto || :
fi
if test -f /sys/fs/cgroup/memory.events; then head /sys/fs/cgroup/memory.events; fi
