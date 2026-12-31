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
