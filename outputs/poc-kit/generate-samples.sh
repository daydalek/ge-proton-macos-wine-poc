#!/bin/bash
set -euo pipefail
kit="$(cd "$(dirname "$0")" && pwd -P)"
project="$(cd "$kit/../.." && pwd -P)"
ffmpeg="$project/work/poc/stage/deps-x64/bin/ffmpeg"
ffprobe="$project/work/poc/stage/deps-x64/bin/ffprobe"
mkdir -p "$kit/samples"
/usr/bin/arch -x86_64 "$ffmpeg" -y -v error \
  -f lavfi -i 'testsrc2=size=640x480:rate=24' \
  -f lavfi -i 'sine=frequency=440:sample_rate=44100' -t 8 \
  -c:v wmv2 -b:v 1000k -c:a wmav2 -b:a 128k "$kit/samples/test-wmv2.wmv"
/usr/bin/arch -x86_64 "$ffmpeg" -y -v error \
  -f lavfi -i 'testsrc2=size=640x480:rate=24' \
  -f lavfi -i 'sine=frequency=440:sample_rate=44100' -t 8 \
  -c:v mpeg1video -b:v 1000k -c:a mp2 -b:a 128k \
  -f mpeg "$kit/samples/test-mpeg1.mpg"
/usr/bin/arch -x86_64 "$ffmpeg" -y -v error \
  -f lavfi -i 'sine=frequency=440:sample_rate=44100' -t 8 \
  -c:a pcm_s16le "$kit/samples/test-pcm.wav"
for item in wmv2.wmv mpeg1.mpg pcm.wav; do
  /usr/bin/arch -x86_64 "$ffprobe" -v quiet -show_streams -show_format \
    -of json "$kit/samples/test-$item" > "$kit/samples/test-${item%.*}.json"
done
