#!/usr/bin/env python3
"""Reproduce source-only validation in a fresh directory; no builds or installs."""
import argparse
import hashlib
import json
import subprocess
import tarfile
import urllib.request
from pathlib import Path

kit = Path(__file__).resolve().parent
project = kit.parent.parent
ap = argparse.ArgumentParser(description=__doc__)
ap.add_argument('--root', type=Path, default=project / 'work/repro')
ap.add_argument('--cache', type=Path, default=project / 'work')
args = ap.parse_args()
root, cache = args.root.resolve(), args.cache.resolve()
root.mkdir(parents=True, exist_ok=False)
cache.mkdir(parents=True, exist_ok=True)
lock = json.loads((kit / 'source-lock.json').read_text())
for item in lock['sources']:
    archive = cache / item['archive']
    if not archive.exists():
        urllib.request.urlretrieve(item['url'], archive)
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    if digest != item['sha256']:
        raise SystemExit(f'Archive hash mismatch: {archive}')
    with tarfile.open(archive) as tf:
        tf.extractall(root, filter='data')
ge = root / 'proton-ge-custom-GE-Proton11-7'
wine = root / ('wine-' + lock['sources'][1]['revision'])
subprocess.run(['git', 'init', '-q', str(wine)], check=True)
log = []

def apply(patch, excludes=()):
    extra = [f'--exclude={x}' for x in excludes]
    subprocess.run(['git', 'apply', '--check', *extra, str(patch)], cwd=wine, check=True)
    subprocess.run(['git', 'apply', *extra, str(patch)], cwd=wine, check=True)
    log.append({'patch': patch.name, 'excluded_paths': list(excludes)})
    print('Applied:', patch.name, flush=True)

apply(ge / 'patches/wine-hotfixes/wine-wayland/0134-winegstreamer-Don-t-force-x11-display-type.patch')
for patch in sorted((ge / 'patches/ge-video-rework').glob('*.patch')):
    if patch.name.startswith('0006-'):
        apply(patch, ('loader/wine.inf.in',))
        inf = wine / 'loader/wine.inf.in'
        text = inf.read_text()
        old = '11,,winegstreamer.dll,1'
        assert text.count(old) == 1
        inf.write_text(text.replace(old, '11,,winedmo.dll,1'))
        log[-1]['adaptation'] = 'Replace the single winegstreamer registration with winedmo.'
    elif patch.name.startswith('0011-'):
        apply(patch, ('configure',))
        log[-1]['adaptation'] = 'Regenerate configure from configure.ac before building.'
    else:
        apply(patch)
(root / 'application-log.json').write_text(json.dumps(log, indent=2) + '\n')
print('Prepared source:', wine)
print('Build status: source preparation only; configure regeneration required.')
