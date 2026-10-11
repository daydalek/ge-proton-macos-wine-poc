#!/bin/bash
# Use a separately built Wine under this project's work tree.
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/../.." && pwd -P)"
variant="${1:?Usage: run-wine.sh baseline|media /absolute/path/game.exe [args...]}"
shift
case "$variant" in baseline|media) ;; *) echo 'Variant must be baseline or media.' >&2; exit 2;; esac
game="${1:?Provide an absolute EXE path}"
shift
case "$game" in /*) ;; *) echo 'Provide an absolute EXE path.' >&2; exit 2;; esac
test -f "$game"
stage="$project_dir/work/poc/stage/$variant"
prefix="$project_dir/work/poc/prefixes/$variant"
logs="$project_dir/work/poc/logs/$variant"
test -x "$stage/bin/wine"
test -x "$stage/bin/wineserver"
mkdir -p "$prefix" "$logs"
export WINEPREFIX="$prefix"
export WINESERVER="$stage/bin/wineserver"
export WINELOADER="$stage/bin/wine"
export PATH="$stage/bin:/usr/bin:/bin:/usr/sbin:/sbin"
unset WINEARCH WINEDLLPATH WINEDLLOVERRIDES WINE_D3D_CONFIG
unset DYLD_LIBRARY_PATH DYLD_FALLBACK_LIBRARY_PATH LD_LIBRARY_PATH
export WINEDEBUG="${POC_WINEDEBUG:-+timestamp,+pid,+tid,+loaddll,+quartz,+dmo,+wmvcore}"
stamp="$(date +%Y%m%d-%H%M%S)-$$"
log="$logs/$stamp.log"
echo "Log: $log"
cd "$(dirname "$game")"
{
  echo "Wine: $stage/bin/wine"
  echo "Prefix: $prefix"
  /usr/bin/file "$stage/bin/wine" "$game"
  /usr/bin/arch -x86_64 "$stage/bin/wine" --version
  /usr/bin/arch -x86_64 "$stage/bin/wine" wineboot -u
  /usr/bin/arch -x86_64 "$stage/bin/wine" "$game" "$@"
} > "$log" 2>&1
