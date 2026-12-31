"""Generate the shared comparison corpus or verify a run against exact moments."""
import csv
import hashlib
from pathlib import Path
import struct
import sys

def pack(points, kind=3):
    header = struct.pack('<BI', 1, kind)
    if kind == 3:
        header += struct.pack('<I', 1)
    data = header + struct.pack('<I', len(points)) + b''.join(struct.pack('<dd', *p) for p in points)
    return struct.pack('<I', len(data)) + data

def zones():
    with open('zones.bin', 'rb') as f:
        for _ in range(96):
            n, = struct.unpack('<I', f.read(4))
            yield list(struct.iter_unpack('<dd', f.read(n)[13:]))
        assert not f.read()

def pairs(p):
    x, y = map(min, zip(*p))
    u, v = map(max, zip(*p))
    w, h = u-x, v-y
    a, b = x+w/2, y+h/2
    yield pack(p)
    for line in [[(a-w/32,b),(a+w/32,b)], [(x-w/8,b),(u+w/8,b)], p[:2],
                 [p[0],p[len(p)//2]], [p[0],p[len(p)//4]], [p[len(p)//3],p[2*len(p)//3]]]:
        yield pack(line, 2)
    for l,d,r,t in [(a-w/16,b-h/16,a+w/16,b+h/16), (a,y-h/8,u+w/8,v+h/8),
                    (u,y,u+w/8,v), (x-w/4,y,x-w/8,v),
                    (x-w/8,y-h/8,u+w/8,v+h/8), (x,y,a,b)]:
        yield pack([(l,d),(r,d),(r,t),(l,t),(l,d)])

def moments(points):
    scale = max(c.as_integer_ratio()[1] for p in points for c in p)
    xy = [(int(x*scale),int(y*scale)) for x,y in points]
    w = sx = sy = 0
    for (x,y),(u,v) in zip(xy,xy[1:]):
        det = x*v-y*u
        w += det
        sx += (x+u)*det
        sy += (y+v)*det
    return [abs(w)/(2*scale**2),sx/(3*w*scale),sy/(3*w*scale)]

data = b''.join(record for p in zones() for record in pairs(p))
assert hashlib.sha256(data).hexdigest() == '70b64c2106a79d4a0ca2c42670887e866a86ce7b78fc87394f775431c4b10137'
if len(sys.argv) == 1:
    Path('pairs.bin').write_bytes(data)
for file in sys.argv[1:]:
    with open(file) as f:
        rows = csv.reader(f)
        for i,p in enumerate(zones()):
            row = next(rows)
            assert row[:2] == ['verify', str(i)] and list(map(float,row[2:])) == moments(p), (file,i,row)
        print(file, '96 exact areas and centroids')

# Retain the 174 earlier false negatives by zero-based zone and probe.
# A strict crossing of a valid boundary edge establishes both sides.
def turn(a,b,c):
    return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])

rings = list(zones())
with open(Path(__file__).with_name('cases')/'crossings.csv') as f:
    misses = list(csv.DictReader(f))
    assert len(misses) == 174
    for row in misses:
        points = rings[int(row['zone'])]
        line = list(pairs(points))[1+int(row['line'])]
        a,b = struct.iter_unpack('<dd',line[13:])
        scale = max(c.as_integer_ratio()[1] for p in points+[a,b] for c in p)
        *xy,a,b = [(int(x*scale),int(y*scale)) for x,y in points+[a,b]]
        count = sum(turn(a,b,c)*turn(a,b,d)<0 and turn(c,d,a)*turn(c,d,b)<0
                    for c,d in zip(xy,xy[1:]))
        assert count == int(row['proper_crossings']) and count>0
