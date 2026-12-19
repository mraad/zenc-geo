//! The Rust `geo` side of bench-relate.zc: same data file, workloads, checksum and output.
//!
//!   bench-relate-rs <file> <reps>
//!
//! Each operation uses the fastest public function of `geo`: the `Intersects` and `Contains`
//! traits without preparation, and `relate` where there is no other way.

use geo::algorithm::relate::PreparedGeometry;
use geo::dimensions::Dimensions;
use geo::relate::IntersectionMatrix;
use geo::{Contains, Coord, CoordsIter, Intersects, LineString, Point, Polygon, Relate, coordinate_position::CoordPos};
use std::hint::black_box;
use std::time::Instant;

const WARMUP: usize = 2;
const SMALL: usize = 1000;
const MANY: usize = 4;

fn code_of(m: &IntersectionMatrix) -> u64 {
    let pos = [CoordPos::Inside, CoordPos::OnBoundary, CoordPos::Outside];
    let mut c = 0;
    for a in pos {
        for b in pos {
            c = c * 4
                + match m.get(a, b) {
                    Dimensions::Empty => 0,
                    Dimensions::ZeroDimensional => 1,
                    Dimensions::OneDimensional => 2,
                    Dimensions::TwoDimensional => 3,
                };
        }
    }
    c
}

struct Reader<'a>(&'a [u8]);

impl Reader<'_> {
    fn word(&mut self) -> [u8; 8] {
        let (w, rest) = self.0.split_first_chunk().expect("the data file is too short");
        self.0 = rest;
        *w
    }
    fn set(&mut self) -> Vec<Vec<Coord>> {
        let n = u64::from_le_bytes(self.word());
        (0..n)
            .map(|_| {
                self.word(); // the type: main() knows it
                let n = u64::from_le_bytes(self.word());
                (0..n).map(|_| Coord { x: f64::from_le_bytes(self.word()), y: f64::from_le_bytes(self.word()) }).collect()
            })
            .collect()
    }
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let [_, path, reps] = &args[..] else { panic!("usage: bench-relate-rs FILE REPS") };
    let reps: usize = reps.parse().unwrap();
    let data = std::fs::read(path).unwrap();
    let mut r = Reader(&data);
    let polys = |v: Vec<Vec<Coord>>| -> Vec<Polygon> { v.into_iter().map(|c| Polygon::new(LineString(c), vec![])).collect() };
    let a = polys(r.set());
    let b = polys(r.set());
    let l: Vec<LineString> = r.set().into_iter().map(LineString).collect();
    let p: Vec<Point> = r.set().into_iter().map(|c| Point(c[0])).collect();
    let s = polys(r.set());
    let v = l[0].coords_count();
    let n = a.len();

    let bench = |work: &str, op: &str, calls: usize, f: &dyn Fn() -> u64| {
        for _ in 0..WARMUP {
            black_box(f());
        }
        let mut sum = 0;
        let mut t: Vec<f64> = (0..reps)
            .map(|_| {
                let start = Instant::now();
                sum = black_box(f());
                start.elapsed().as_secs_f64() * 1e3
            })
            .collect();
        t.sort_by(f64::total_cmp);
        println!("geo,{work},{op},{v},{calls},{:.4},{:.4},{sum}", t[reps / 2], t[0]);
    };
    let ab = |f: &dyn Fn(&Polygon, &Polygon) -> u64| a.iter().zip(&b).map(|(x, y)| f(x, y)).sum::<u64>();
    let la = |f: &dyn Fn(&LineString, &Polygon) -> u64| l.iter().zip(&a).map(|(x, y)| f(x, y)).sum::<u64>();
    let many = MANY * SMALL;

    bench("polygon-polygon", "intersects", n, &|| ab(&|x, y| x.intersects(y) as u64));
    bench("polygon-polygon", "contains", n, &|| ab(&|x, y| x.contains(y) as u64));
    bench("polygon-polygon", "touches", n, &|| ab(&|x, y| x.relate(y).is_touches() as u64));
    bench("polygon-polygon", "relate", n, &|| ab(&|x, y| code_of(&x.relate(y))));
    bench("line-polygon", "intersects", n, &|| la(&|x, y| x.intersects(y) as u64));
    bench("line-polygon", "crosses", n, &|| la(&|x, y| x.relate(y).is_crosses() as u64));
    bench("line-polygon", "relate", n, &|| la(&|x, y| code_of(&x.relate(y))));
    bench("polygon-points", "contains", many, &|| (0..many).map(|k| a[k / SMALL].contains(&p[k]) as u64).sum());
    bench("polygon-points prepared", "contains", many, &|| {
        (0..MANY)
            .map(|i| {
                let q = PreparedGeometry::from(&a[i]);
                p[i * SMALL..(i + 1) * SMALL].iter().map(|x| q.relate(x).is_contains() as u64).sum::<u64>()
            })
            .sum()
    });
    bench("polygon-small", "intersects", many, &|| (0..many).map(|k| a[k / SMALL].intersects(&s[k]) as u64).sum());
    let small = |f: &dyn Fn(&IntersectionMatrix) -> u64| {
        (0..MANY)
            .map(|i| {
                let q = PreparedGeometry::from(&a[i]);
                s[i * SMALL..(i + 1) * SMALL].iter().map(|x| f(&q.relate(x))).sum::<u64>()
            })
            .sum()
    };
    bench("polygon-small prepared", "intersects", many, &|| small(&|m| m.is_intersects() as u64));
    bench("polygon-small prepared", "contains", many, &|| small(&|m| m.is_contains() as u64));
    bench("polygon-small prepared", "relate", many, &|| small(&code_of));
}
