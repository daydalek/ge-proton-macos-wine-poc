#!/usr/bin/env python3
import hashlib
import json
import urllib.request
from pathlib import Path

kit = Path(__file__).resolve().parent
cache = kit.parent.parent / 'work'
cache.mkdir(exist_ok=True)
for item in json.loads((kit / 'dependency-lock.json').read_text()):
    path = cache / item['archive']
    if not path.exists():
        print('Downloading', item['archive'], flush=True)
        urllib.request.urlretrieve(item['url'], path)
    if hashlib.sha256(path.read_bytes()).hexdigest() != item['sha256']:
        raise SystemExit(f'Hash mismatch: {path}')
    print('Verified', item['archive'])
vulkan_cache = cache / 'poc/cache/wine'
vulkan_cache.mkdir(parents=True, exist_ok=True)
for item in json.loads((kit / 'vulkan-generation-lock.json').read_text()):
    path = vulkan_cache / item['file']
    if not path.exists():
        urllib.request.urlretrieve(item['url'], path)
    if hashlib.sha256(path.read_bytes()).hexdigest() != item['sha256']:
        raise SystemExit(f'Hash mismatch: {path}')
    print('Verified', item['file'])
