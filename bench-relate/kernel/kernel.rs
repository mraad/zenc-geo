// See kernel.zc. `unchecked` (--cfg unchecked) removes the bounds checks, as in the other two.
use std::time::Instant;

#[inline]
fn ray_step(qx: f64, qy: f64, ax: f64, ay: f64, bx: f64, by: f64) -> i32 {
    if ax < qx && bx < qx { return 0; }
    if qx == bx && qy == by { return -1; }
    if ay == qy && by == qy {
        let lo = if ax > bx { bx } else { ax };
        let hi = if ax > bx { ax } else { bx };
        return if qx >= lo && qx <= hi { -1 } else { 0 };
    }
    if (ay > qy && by <= qy) || (by > qy && ay <= qy) {
        let l = (ax - qx) * (by - qy);
        let r = (ay - qy) * (bx - qx);
        let det = l - r;
        if det.abs() < (l + r).abs() * 3.3306690621773724e-16 { return -1; }
        let mut s = if det > 0.0 { 1 } else if det < 0.0 { -1 } else { 0 };
        if s == 0 { return -1; }
        if by < ay { s = -s; }
        return if s > 0 { 1 } else { 0 };
    }
    0
}

#[cfg(not(unchecked))]
macro_rules! at { ($a:expr, $i:expr) => { $a[$i] } }
#[cfg(unchecked)]
macro_rules! at { ($a:expr, $i:expr) => { unsafe { *$a.get_unchecked($i) } } }

#[inline(never)]
fn inside(qx: f64, qy: f64, xs: &[f64], ys: &[f64], n: usize) -> i32 {
    let mut odd = 0;
    for i in 1..n {
        let s = ray_step(qx, qy, at!(xs, i - 1), at!(ys, i - 1), at!(xs, i), at!(ys, i));
        if s < 0 { return 2; }
        odd ^= s;
    }
    odd
}

fn rnd(seed: &mut u64) -> f64 {
    *seed = seed.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
    (*seed >> 33) as f64 / 2147483648.0
}

fn main() {
    let n = 10001usize;
    let (mut xs, mut ys) = (vec![0.0; n], vec![0.0; n]);
    let mut seed = 1u64;
    for i in 0..n - 1 {
        let a = 2.0 * std::f64::consts::PI * i as f64 / (n - 1) as f64;
        let r = 0.6 + 0.4 * rnd(&mut seed);
        xs[i] = r * a.cos();
        ys[i] = r * a.sin();
    }
    xs[n - 1] = xs[0];
    ys[n - 1] = ys[0];
    let mut best = 1e300f64;
    let mut sum = 0i64;
    for _ in 0..20 {
        let t0 = Instant::now();
        sum = 0;
        seed = 2;
        for _ in 0..2000 {
            let x = 2.0 * rnd(&mut seed) - 1.0;
            let y = 2.0 * rnd(&mut seed) - 1.0;
            sum += inside(x, y, &xs, &ys, n) as i64;
        }
        best = best.min(t0.elapsed().as_secs_f64() * 1e3);
    }
    println!("{best:.3},{sum}");
}
