# GE-Proton macOS Wine PoC

Apple Silicon macOS build using an x86-64 host under Rosetta and i386/x86_64 Windows modules.

Reproducible recipes, locked inputs, platform and VMR7 patches, probes, and playback evidence are under `outputs/poc-kit`. The feasibility report is under `outputs`. Local source/build trees, installed Wine runtimes, and large archives remain under the same project directory.

Wine source repository: `work/repro/wine-46b29104e3741fe23bf5e2547196a253aab88c89`. Its `codex/macos-media-fix` branch contains the code changes on top of the prepared GE media baseline.
