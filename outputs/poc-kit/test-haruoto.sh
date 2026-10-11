#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")/../.." && pwd -P)"
package="$project/outputs/wine-poc"
data="$project/work/poc/game-tests/haruoto"
copy="$project/work/poc/game-tests/haruoto-copy"
source="${1:-$HOME/game/春天的足音}"
if ! test -f "$copy/haruoto.exe"; then
  mkdir -p "$copy"
  cp -cR "$source/." "$copy/"
fi
export WINE_POC_DATA="$data"
"$package/run.sh" media "$package/media/lib/wine/x86_64-windows/reg.exe" add \
  'HKCU\Software\Wine\AppDefaults\haruoto.exe\Direct3D' /v renderer /t REG_SZ /d gdi /f
exec "$package/run.sh" media "$copy/haruoto.exe"
