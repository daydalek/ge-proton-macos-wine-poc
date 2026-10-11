#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/../.." && pwd -P)"
variant="${1:?Usage: build-wine.sh baseline|media}"
root="$project_dir/work/poc"
tools="$root/tools"
deps="$root/stage/deps-x64"
platform_flags=()
case "$variant" in
  baseline)
    src="$project_dir/work/src/wine-wine-11.0"
    if ! test -d "$src"; then src="$project_dir/work/repro/wine-wine-11.0"; fi
    ;;
  media) src="$project_dir/work/repro/wine-46b29104e3741fe23bf5e2547196a253aab88c89"; platform_flags=(--disable-amd_ags_x64 --disable-loader64) ;;
  *) exit 2 ;;
esac
export PATH="$tools/bin:$tools/llvm-mingw-20260616-ucrt-macos-universal/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export CC='/usr/bin/clang -arch x86_64'
export CXX='/usr/bin/clang++ -arch x86_64'
export PKG_CONFIG_LIBDIR="$deps/lib/pkgconfig:$deps/share/pkgconfig"
export PKG_CONFIG_PATH=''
export CPPFLAGS="-I$deps/include"
export LDFLAGS="-L$deps/lib -Wl,-rpath,$deps/lib"
unset WINEDLLPATH WINEPREFIX WINELOADER WINESERVER WINEARCH
unset DYLD_LIBRARY_PATH DYLD_FALLBACK_LIBRARY_PATH LD_LIBRARY_PATH
test -x "$tools/bin/bison"
test -x "$tools/bin/autoconf"
test -x "$tools/llvm-mingw-20260616-ucrt-macos-universal/bin/lld-link"
mkdir -p "$root/build/$variant" "$root/stage/$variant" "$root/logs/$variant"
if test "$variant" = media; then
  for patch_name in macos-platform.patch macos-vmr7-window.patch wow64-demuxer-cleanup.patch quartz-child-window-position.patch; do
  patch_file="$project_dir/outputs/poc-kit/$patch_name"
  if git -C "$src" apply --check "$patch_file" 2>/dev/null; then
    git -C "$src" apply "$patch_file"
  else
    git -C "$src" apply --reverse --check "$patch_file"
  fi
  done
  (cd "$src" && "$tools/bin/autoconf" && "$tools/bin/autoheader" && ./tools/make_requests) \
    > "$root/logs/$variant/regenerate.log" 2>&1
  XDG_CACHE_HOME="$root/cache" python3 "$src/dlls/winevulkan/make_vulkan" \
    > "$root/logs/$variant/make-vulkan.log" 2>&1
  (cd "$src" && ./tools/make_specfiles) \
    > "$root/logs/$variant/make-specfiles.log" 2>&1
fi
cd "$root/build/$variant"
"$src/configure" --host=x86_64-apple-darwin \
  --enable-archs=i386,x86_64 --with-mingw=llvm-mingw \
  --with-ffmpeg --with-coreaudio --with-freetype \
  --without-x --without-wayland --without-pulse --without-alsa \
  "${platform_flags[@]}" \
  --disable-tests --prefix="$root/stage/$variant" \
  > "$root/logs/$variant/configure.log" 2>&1
make -j"${POC_JOBS:-4}" > "$root/logs/$variant/build.log" 2>&1
make install > "$root/logs/$variant/install.log" 2>&1
echo "Installed: $root/stage/$variant"
