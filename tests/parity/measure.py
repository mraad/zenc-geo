"""Independent rational moments and exhaustive nearest-pair checks, seed 5."""
from fractions import Fraction as F
from math import hypot, ulp
from random import Random
from struct import pack
from subprocess import check_output
import sys

def record(points, kind):
    data = pack('<BI',1,kind) + (pack('<I',1) if kind == 3 else b'')
    data += pack('<I',len(points)) + b''.join(pack('<dd',*p) for p in points)
    return pack('<I',len(data)) + data

def moments(rings):
    w = x = y = 0
    for (a,b),(c,d) in zip(rings,rings[1:]):
        t = a*d-b*c
        w += t
        x += (a+c)*t
        y += (b+d)*t
    return abs(w)/2, x/(3*w), y/(3*w)

def candidates(a,b,reverse):
    for x,y in a:
        for (u,v),(s,t) in zip(b,b[1:]):
            dx,dy = s-u,t-v
            f = max(0,min(1,((x-u)*dx+(y-v)*dy)/(dx*dx+dy*dy)))
            m,n = u+dx*f,v+dy*f
            yield (x-m)**2+(y-n)**2, (m,n,x,y) if reverse else (x,y,m,n)

rng = Random(5)
data = bytearray()
cases = []
for i in range(500):
    scale = 2.**rng.choice([-400,-150,-20,0,30,150,400])
    base = rng.choice([0.,1e12,-1e10])
    def point(x,y):
        return ((base+x)*scale,(base+y)*scale)
    a = [point(0,0),point(rng.uniform(4,9),0),point(3,rng.uniform(4,9)),point(0,2)]
    if i%2:
        a.reverse()
    a = a[i%4:]+a[:i%4]
    a.append(a[0])
    b = [point(rng.uniform(12,20),rng.uniform(-5,12)) for _ in range(3)]
    data += record(a,3)+record(b,2)
    cases.append(([(F(x),F(y)) for x,y in a],[(F(x),F(y)) for x,y in b]))
rows = check_output([sys.argv[1]],input=data).splitlines()
assert len(rows)==len(cases)
for i,((a,b),row) in enumerate(zip(cases,rows)):
    values = list(map(float,row.split()))
    assert values[:3]==list(map(float,moments(a))), (i,row,moments(a))
    pairs = list(candidates(a,b,False))+list(candidates(b,a,True))
    best = min(s for s,_ in pairs)
    assert any(values[3:7]==list(map(float,p)) for s,p in pairs if s==best), (i,row)
    p,q,r,s = next(p for d,p in pairs if d==best)
    d = values[7]
    assert abs(d-hypot(p-r,q-s))<=2*ulp(d), (i,row)
    assert values[8]==(F(d)**2>=best), (i,row)
print(len(rows),'rational checks passed')
