#!/usr/bin/env python3
"""The two mods as zips for a mod manager (ModManFX, OvGME): package.py <out folder>  ->  CommsBridge.zip, GroundCrewCart.zip, and both in one,
CommsBridge-GroundCrewCart-<version>.zip (ED's User Files take one file; it's the one for players).
Each mirrors the Saved Games folder. Only files git knows are put in, as they are in the working folder; and in the mod's own folder the guides (guide.py, PAGES), and the licence and the example
they point at (ALSO)."""
import os, re, subprocess, sys, time, zipfile
import guide
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODS = {'CommsBridge': ('Mods/tech/CommsBridge/', 'Scripts/Hooks/'), 'GroundCrewCart': ('Mods/tech/GroundCrewCart/',)}
NOTICE = 'THIS MATERIAL IS NOT MADE OR SUPPORTED BY EAGLE DYNAMICS SA'         # (their licence, 4.1 e: with the maker's name and email address)
now = time.localtime()[:6]
def ofMap(name, data):
    """does a file have places on a DCS map in it (pairs of map metres), or is it one of a map's own? (29 Dec: read on the player's PC, never given away)"""
    return re.search(r'\.rn\d$|Taxiways/', name) or not name.endswith('.png') and len(re.findall(rb'-?\d{4,6}(?:\.\d+)?, ?-?\d{4,6}(?:\.\d+)?\b', data)) > 2
files = subprocess.run(['git', 'ls-files', '-z', 'Mods', 'Scripts'], cwd=ROOT, capture_output=True, check=True).stdout.decode().split('\0')
also = subprocess.run(['git', 'ls-files', '-z', '--', *guide.ALSO], cwd=ROOT, capture_output=True, check=True).stdout.decode().split('\0')[:-1]
for mod, where in MODS.items():
    out = os.path.join(sys.argv[1], mod + '.zip')
    with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
        names = [f for f in files if f.startswith(where)]
        def put(f, data):
            i = zipfile.ZipInfo(f, now); i.compress_type = zipfile.ZIP_DEFLATED; i.external_attr = 0o644 << 16
            z.writestr(i, data)
        with open(os.path.join(ROOT, where[0], 'entry.lua'), encoding='utf8') as h:
            if NOTICE not in h.read(): sys.exit('%s: entry.lua is without the notice ED asks for' % mod)
        for f in names:
            with open(os.path.join(ROOT, f), 'rb') as h: data = h.read()
            if ofMap(f, data): sys.exit('%s has places on a map in it: nothing of a map comes with the mods' % f)
            put(f, data)
        pages = [(name, file) for name, (file, only) in guide.PAGES.items() if only in (None, mod)]
        for name, file in pages: put(where[0] + file, guide.page(name).encode('utf8'))
        for of, (to, only) in guide.ALSO.items():
            mine = [f for f in also if f == of or f.startswith(of + '/')]
            if not mine: sys.exit('%s is not there' % of)
            for f in mine if only in (None, mod) else ():
                with open(os.path.join(ROOT, f), 'rb') as h: put(where[0] + to + f[len(of):], h.read())
    print('%s: %d files and %s, %.1f MB' % (out, len(names), ' and '.join(file for _, file in pages), os.path.getsize(out) / 1e6))
# both in one: what's in the two, side by side
def version(mod):
    with open(os.path.join(ROOT, MODS[mod][0], 'entry.lua'), encoding='utf8') as h: return re.search(r'version\s*=\s*"([^"]+)"', h.read())[1]
if len({version(m) for m in MODS}) != 1: sys.exit('the two mods have different versions')
out = os.path.join(sys.argv[1], 'CommsBridge-GroundCrewCart-%s.zip' % version('CommsBridge'))
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
    for mod in MODS:
        with zipfile.ZipFile(os.path.join(sys.argv[1], mod + '.zip')) as one:
            for i in one.infolist():
                if i.filename in z.namelist(): sys.exit('%s is in both' % i.filename)
                z.writestr(i, one.read(i))
print('%s: both, %.1f MB' % (out, os.path.getsize(out) / 1e6))
if sum(len([f for f in files if f.startswith(w)]) for w in MODS.values()) != len([f for f in files if f]): sys.exit('some files are in neither')
