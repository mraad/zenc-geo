# Geometry backlog after 0.4.2

Keep each operation on the general Geom engine. Start with finite Cartesian
coordinates. Define empty and degenerate results before adding fast paths.
Compare with GEOS and keep an independent regression for each disagreement.

## Point location and linear referencing

- [ ] `point_on_surface` — choose a point inside a polygon for a label. Test concave shells, holes and disconnected parts.
- [ ] `line_interpolate_point` — find a coordinate at a distance along a line. Cover repeated vertices, endpoints and out-of-range distances.
- [ ] `line_locate_point` — find the distance along a line to the closest projection. Specify ties and zero-length lines.

## Bounding geometries

- [ ] `minimum_rotated_rectangle` — reuse the hull for a minimum-area rectangle. Check coverage and degenerate hulls.
- [ ] `minimum_bounding_circle` — return the center and radius. Check containment and two- and three-point support sets.

## Shape similarity

- [ ] `hausdorff_distance` — implement discrete symmetric distance. Check direction, symmetry and densification.
- [ ] `frechet_distance` — implement discrete trajectory distance with a rolling row. Check reversed paths and unequal sampling.

## Simplification

- [ ] `simplify` — implement Douglas–Peucker with a bounded explicit stack. Preserve endpoints and test zero tolerance.
- [ ] `simplify_preserve_topology` — check proposed removals against neighboring edges. Preserve valid shells, holes and component relationships.

## Resume from 0.4.2

The six changes on `geo-0.4.1-0.4.2` build on `a6ca66b`. See
[the benchmark report](../docs/geom-04.md#042-follow-up) at `7b4cb0c`.
Mac and Spark1 passed the smoke tests and rational checks. The large CSV
replay ran on the Mac only. The Spark1 scratch directory was removed.

From the zenc-geo root, with the sibling Zen C compiler available, run

```sh
./tests.sh
./tests/parity/measure.sh
./tests/parity/run.sh --suite --show 10
```

1. Triage the differential suite first. Expect a nonzero exit. The Mac
   baseline across 4,744 cases had 744 mismatches, 552 marked explained,
   24 skips and hash `9075981ed8c688c6`. Start with one of the 192
   unclassified comparisons. Reduce it to a regression fixture and verify
   the expected answer independently before changing Geom. Track GEOS
   crashes separately.
2. Benchmark nearest-first traversal with two large lines or polygons.
   The 96-zone point queries bypass that tree. Keep the native baseline
   unchanged and check answers before comparing timings.
3. Check the status of the base branch and PR #20 before publishing.
   For the next API addition, start with the point-on-surface cases above.
