#!/bin/bash
set -euo pipefail
kit="$(cd "$(dirname "$0")" && pwd -P)"
project="$(cd "$kit/../.." && pwd -P)"
toolchain="$project/work/poc/tools/llvm-mingw-20260616-ucrt-macos-universal/bin"
for target in i686 x86_64; do
    case "$target" in i686) bits=x86;; x86_64) bits=x64;; esac
    "$toolchain/$target-w64-mingw32-clang" -Wall -O2 -municode \
      "$kit/media-probe.c" -o "$kit/media-probe-$bits.exe" \
      -lole32 -loleaut32 -lstrmiids -luuid
    "$toolchain/$target-w64-mingw32-clang" -Wall -O2 -municode \
      "$kit/child-window-probe.c" -o "$kit/child-window-probe-$bits.exe" \
      -lole32 -loleaut32 -lstrmiids -luuid
done
