#!/usr/bin/env python3
"""Package local Wine installs and rewrite private dependency paths for relocation."""
import hashlib
import json
import os
import shutil
import subprocess
from pathlib import Path

kit = Path(__file__).resolve().parent
project = kit.parent.parent
stage = project / 'work/poc/stage'
manifest_files = [kit / 'media-probe.c', *sorted(kit.glob('media-probe-*.exe')),
                  *sorted((kit / 'samples').iterdir())]
(kit / 'probe-and-sample-manifest.json').write_text(json.dumps([
    {'file': str(file.relative_to(kit)), 'bytes': file.stat().st_size,
     'sha256': hashlib.sha256(file.read_bytes()).hexdigest()}
    for file in manifest_files], indent=2) + '\n')
package = kit.parent / 'wine-poc'
if package.exists():
    raise SystemExit(f'Package directory already exists: {package}')
for variant in ('baseline', 'media'):
    assert (stage / variant / 'bin/wine').is_file(), f'Missing install: {variant}'
    shutil.copytree(stage / variant, package / variant, symlinks=True)
shutil.copytree(stage / 'deps-x64/lib', package / 'deps/lib', symlinks=True)
shutil.copytree(kit / 'samples', package / 'samples')
shutil.copytree(kit / 'licenses', package / 'licenses')
for name in ('media-probe-x86.exe', 'media-probe-x64.exe', 'media-probe.c',
             'child-window-probe-x86.exe', 'child-window-probe-x64.exe', 'child-window-probe.c',
             'run-packaged.sh', 'probe-packaged.sh', 'README.md',
             'source-lock.json', 'dependency-lock.json', 'macos-platform.patch', 'macos-vmr7-window.patch', 'wow64-demuxer-cleanup.patch', 'quartz-child-window-position.patch', 'haruoto-test-results.json', 'camus-test-results.json', 'rewrite-test-results.json', 'wow64-demuxer-cleanup-fix.json',
             'playback-test-results.json', 'vmr7-fix-build-configuration.json',
             'vulkan-generation-lock.json', 'probe-and-sample-manifest.json',
             'platform-patch-check.json', 'build-configuration.json'):
    shutil.copy2(kit / name, package / name)
os.rename(package / 'run-packaged.sh', package / 'run.sh')
os.rename(package / 'probe-packaged.sh', package / 'probe.sh')
for script in ('run.sh', 'probe.sh'):
    (package / script).chmod(0o755)
deps_prefix = str(stage / 'deps-x64')
macho_magics = (b'\xcf\xfa\xed\xfe', b'\xce\xfa\xed\xfe', b'\xca\xfe\xba\xbe', b'\xbe\xba\xfe\xca')
audit = []
for file in sorted(package.rglob('*')):
    if not file.is_file() or file.is_symlink():
        continue
    with file.open('rb') as stream:
        if stream.read(4) not in macho_magics:
            continue
    def output(*args):
        return subprocess.check_output(args, text=True)
    original = output('/usr/bin/otool', '-L', str(file))
    changes = []
    for line in original.splitlines()[1:]:
        dependency = line.strip().split(' (')[0]
        if dependency.startswith(deps_prefix + '/'):
            replacement = '@rpath/' + Path(dependency).name
            subprocess.run(['/usr/bin/install_name_tool', '-change', dependency,
                            replacement, str(file)], check=True, capture_output=True)
            changes.append([dependency, replacement])
    id_lines = output('/usr/bin/otool', '-D', str(file)).splitlines()[1:]
    for name in id_lines:
        if name.startswith(deps_prefix + '/'):
            subprocess.run(['/usr/bin/install_name_tool', '-id', '@rpath/' + Path(name).name,
                            str(file)], check=True, capture_output=True)
    rpath = '@loader_path/' + os.path.relpath(package / 'deps/lib', file.parent)
    load_commands = output('/usr/bin/otool', '-l', str(file))
    # Free the old command space before adding the package-relative dependency path.
    if 'path ' + deps_prefix + '/lib ' in load_commands:
        subprocess.run(['/usr/bin/install_name_tool', '-delete_rpath', deps_prefix + '/lib',
                        str(file)], check=True, capture_output=True)
    if 'path ' + rpath + ' ' not in load_commands:
        subprocess.run(['/usr/bin/install_name_tool', '-add_rpath', rpath, str(file)],
                       check=True, capture_output=True)
    subprocess.run(['/usr/bin/codesign', '--force', '--sign', '-', str(file)],
                   check=True, capture_output=True)
    relocated = output('/usr/bin/otool', '-L', str(file))
    if deps_prefix in relocated:
        raise SystemExit(f'Unrelocated dependency in {file}')
    for line in relocated.splitlines()[1:]:
        dependency = line.strip().split(' (')[0]
        if dependency.startswith('/') and not dependency.startswith(('/usr/lib/', '/System/Library/')):
            raise SystemExit(f'External runtime dependency in {file}: {dependency}')
    subprocess.run(['/usr/bin/codesign', '--verify', str(file)], check=True, capture_output=True)
    audit.append({'file': str(file.relative_to(package)), 'changes': changes,
                  'rpath': rpath, 'dependencies': relocated,
                  'load_commands': output('/usr/bin/otool', '-l', str(file))})
(package / 'packaging-audit.json').write_text(json.dumps(audit, indent=2) + '\n')
print(f'Packaged {len(audit)} Mach-O files: {package}')
