"""Download current OpenStreetMap data around the play area into tools/akadem/cache/.

Usage: python tools/akadem/fetch_osm.py

Data (c) OpenStreetMap contributors, ODbL. Uses the main OSM API (api.openstreetmap.org),
which serves the live database, so the result is as fresh as OSM itself.
"""
import json
import math
import time
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
CACHE = HERE / 'cache'
API = 'https://api.openstreetmap.org/api/0.6'
UA = 'UltraAcademMapTool/0.1 (game prototype)'
MARGIN_M = 450  # backdrop around the play area


def get(url: str) -> bytes:
    for attempt in range(4):
        try:
            req = urllib.request.Request(url, headers={'User-Agent': UA})
            with urllib.request.urlopen(req, timeout=180) as r:
                return r.read()
        except Exception as exc:  # network hiccups: retry a few times
            print(f'  retry {attempt + 1}: {exc}')
            time.sleep(3 * (attempt + 1))
    raise RuntimeError(f'cannot fetch {url}')


def main():
    CACHE.mkdir(exist_ok=True)
    ll = json.loads((HERE / 'boundary.json').read_text(encoding='utf-8'))['latlon']
    lat0 = sum(p[0] for p in ll) / len(ll)
    dlat = MARGIN_M / 111_000
    dlon = MARGIN_M / (111_000 * math.cos(math.radians(lat0)))
    s, n = min(p[0] for p in ll) - dlat, max(p[0] for p in ll) + dlat
    w, e = min(p[1] for p in ll) - dlon, max(p[1] for p in ll) + dlon
    print(f'bbox lon {w:.4f}..{e:.4f} lat {s:.4f}..{n:.4f}')
    data = get(f'{API}/map?bbox={w:.5f},{s:.5f},{e:.5f},{n:.5f}')
    (CACHE / 'area.osm').write_bytes(data)
    print(f'area.osm: {len(data) / 1e6:.1f} MB')

    # Multipolygons (forests, courtyards) can reach outside the bbox: fetch them whole.
    root = ET.fromstring(data)
    rel_dir = CACHE / 'relations'
    rel_dir.mkdir(exist_ok=True)
    for old in rel_dir.glob('*.osm'):
        old.unlink()
    for rel in root.iter('relation'):
        tags = {t.get('k'): t.get('v') for t in rel.findall('tag')}
        if tags.get('type') != 'multipolygon':
            continue
        if not any(k in tags for k in ('building', 'natural', 'landuse', 'leisure', 'amenity')):
            continue
        if tags.get('natural') == 'water' or 'water' in tags:  # the Ob reservoir is huge and off-map
            continue
        rid = rel.get('id')
        (rel_dir / f'{rid}.osm').write_bytes(get(f'{API}/relation/{rid}/full'))
        print(f'  relation {rid} {tags.get("name", "")}')
    (CACHE / 'fetched.txt').write_text(time.strftime('%Y-%m-%d %H:%M:%S %z') + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
