//! The Rust `geo` side of bench-relate.zc: same data file, workloads, checksum and output.
//!
//!   bench-relate-rs <file> <reps>
//!   bench-relate-rs batch <file> <pairs> <passes> <threads...>     the Rust side of bench-batch.zc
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

/// The same pairs, blocks of pairs, checksum and output as bench-batch.zc.
fn batch(path: &str, n: usize, passes: usize, threads: &[usize]) {
    let data = std::fs::read(path).unwrap();
    let mut r = Reader(&data);
    let mut polys = || -> Vec<Polygon> { r.set().into_iter().map(|c| Polygon::new(LineString(c), vec![])).collect() };
    let (a, b) = (polys(), polys());
    let v = a[0].exterior().0.len() - 1;
    let block = 1 + 6400 / (22 + 2 * v);
    let intersects = |i: usize, x: &Polygon, y: &Polygon| x.intersects(y) as u64 * (i as u64 % 1000 + 1);
    let relate = |i: usize, x: &Polygon, y: &Polygon| {
        let code = code_of(&x.relate(y));
        (0..9).map(|k| b"F012"[(code >> (16 - 2 * k)) as usize & 3] as u64 * ((i as u64 + k) % 1000 + 1)).sum()
    };
    let ops: [(&str, &(dyn Fn(usize, &Polygon, &Polygon) -> u64 + Sync)); 2] = [("intersects", &intersects), ("relate", &relate)];
    for (op, f) in ops {
        for &t in threads {
            let work = |k: usize| {
                (k * block..n)
                    .step_by(t * block)
                    .flat_map(|from| from..(from + block).min(n))
                    .map(|i| f(i, &a[i % a.len()], &b[(i + i / a.len()) % b.len()]))
                    .sum::<u64>()
            };
            let mut sum = 0;
            let mut ms: Vec<f64> = (0..=passes)
                .map(|_| {
                    let start = Instant::now();
                    sum = std::thread::scope(|s| {
                        let others: Vec<_> = (1..t).map(|k| s.spawn(move || work(k))).collect();
                        work(0) + others.into_iter().map(|h| h.join().unwrap()).sum::<u64>()
                    });
                    start.elapsed().as_secs_f64() * 1e3
                })
                .skip(1)
                .collect();
            ms.sort_by(f64::total_cmp);
            println!("geo,{op},{v},{n},{t},{:.4},{:.4},{sum}", ms[passes / 2], ms[0]);
        }
    }
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    if args.len() > 5 && args[1] == "batch" {
        let numbers: Vec<usize> = args[3..].iter().map(|x| x.parse().unwrap()).collect();
        return batch(&args[2], numbers[0], numbers[1], &numbers[2..]);
    }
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
