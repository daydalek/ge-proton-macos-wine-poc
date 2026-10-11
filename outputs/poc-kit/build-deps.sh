#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/../.." && pwd -P)"
cd "$project_dir"
root="$project_dir/work/poc"
tools="$root/tools"
deps="$root/stage/deps-x64"
mkdir -p "$tools" "$root/src" "$root/build" "$deps" "$root/logs"
python3 outputs/poc-kit/fetch-deps.py
tar -xJf work/llvm-mingw.tar.xz -C "$tools"
tar -xJf work/m4.tar.xz -C "$root/src"
tar -xJf work/bison.tar.xz -C "$root/src"
tar -xJf work/autoconf.tar.xz -C "$root/src"
tar -xzf work/ffmpeg.tar.gz -C "$root/src"
tar -xzf work/freetype.tar.gz -C "$root/src"
export CC=/usr/bin/clang CXX=/usr/bin/clang++
export PATH="$tools/bin:$tools/llvm-mingw-20260616-ucrt-macos-universal/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
for directory in m4-1.4.20 bison-3.8.2 autoconf-2.72; do
    name="${directory%%-*}"
    (cd "$root/src/$directory"
     ./configure --prefix="$tools" > "$root/logs/$name-configure.log" 2>&1
     make -j4 > "$root/logs/$name-build.log" 2>&1
     make install > "$root/logs/$name-install.log" 2>&1)
done
cmake -S "$root/src/freetype-VER-2-13-3" -B "$root/build/freetype" \
  -DCMAKE_INSTALL_PREFIX="$deps" -DCMAKE_OSX_ARCHITECTURES=x86_64 \
  -DCMAKE_C_COMPILER=/usr/bin/clang -DBUILD_SHARED_LIBS=ON \
  -DFT_DISABLE_BZIP2=ON -DFT_DISABLE_PNG=ON -DFT_DISABLE_HARFBUZZ=ON \
  -DFT_DISABLE_BROTLI=ON -DFT_REQUIRE_ZLIB=ON \
  > "$root/logs/freetype-configure.log" 2>&1
cmake --build "$root/build/freetype" -j4 > "$root/logs/freetype-build.log" 2>&1
cmake --install "$root/build/freetype" > "$root/logs/freetype-install.log" 2>&1
SDK_ROOT="$(xcrun --show-sdk-path)" DEPS_ROOT="$deps" python3 - <<'PY'
import os, re
from pathlib import Path
sdk = Path(os.environ['SDK_ROOT'])
version = re.search(r'#define ZLIB_VERSION "(.*?)"', (sdk/'usr/include/zlib.h').read_text()).group(1)
Path(os.environ['DEPS_ROOT'], 'lib/pkgconfig/zlib.pc').write_text(
    f'prefix=/usr\nName: zlib\nDescription: macOS SDK/system zlib\nVersion: {version}\nLibs: -lz\nCflags:\n')
PY
(cd "$root/src/FFmpeg-9047fa1b084f76b1b4d065af2d743df1b40dfb56"
 ./configure --prefix="$deps" --cc='/usr/bin/clang -arch x86_64' \
   --arch=x86_64 --target-os=darwin --enable-cross-compile \
   --enable-shared --disable-static --disable-autodetect --disable-x86asm \
   --disable-doc --disable-debug --disable-network --disable-everything \
   --enable-avcodec --enable-avformat --enable-avutil --enable-swscale \
   --enable-swresample --enable-avfilter --enable-indev=lavfi \
   --enable-filter=testsrc2,color,format,aresample,sine,scale \
   --enable-demuxer=asf,mpegps,mpegvideo,avi,mov,wav \
   --enable-decoder=wmv1,wmv2,wmv3,vc1,wmav1,wmav2,wmapro,mpeg1video,mpeg2video,mp2,pcm_s16le,h264,wrapped_avframe \
   --enable-parser=mpegvideo,mpegaudio,h264,vc1 \
   --enable-encoder=wmv1,wmv2,wmav2,mpeg1video,mp2,pcm_s16le \
   --enable-muxer=asf,mpeg1system,vob,wav,avi --enable-protocol=file \
   --enable-bsf=h264_mp4toannexb,vc1_asftorcv \
   --extra-ldflags="-Wl,-rpath,$deps/lib" > "$root/logs/ffmpeg-configure.log" 2>&1
 make -j4 > "$root/logs/ffmpeg-build.log" 2>&1
 make install > "$root/logs/ffmpeg-install.log" 2>&1)
echo "Local dependencies installed: $deps"
