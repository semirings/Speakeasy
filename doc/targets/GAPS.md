# What the three target scripts need that S does not have yet

Scripts: `hose_limb.spk`, `gp_face.spk`, `text_grid.spk`. A line ending
`-- GAP n` is written in the syntax we would like. Everything else runs today
(`test/targets_test.dart` parses it with the standard registry).

| # | Gap | Seen in | Proposed form | Where it lives |
|---|-----|---------|---------------|----------------|
| 4 | ~~A list of points~~ | gp | done: `draw stroke through (p), (p), ... on layer "L" of object X [with radius r]` (world positions) | Blender extension |
| 6 | ~~The routines themselves~~ | text | done: `text.find_cuts`, `text.split_regions`, `text.resample_rim`, `text.fill_pieces` | backend `routines.py` |
| 11 | Vector arithmetic | hose | `shoulder + (0, 0, 0.3)`: `+` on vectors, component-wise | base language (or avoid: compute three numbers) |

Done since: gap 7 (`get the <property> of <path>` and `call routine ...` put their value in `it` and `the result`; routines live in `backend/src/whetstone_be/routines.py`), gap 3 in part (`select [also|without] vertices|edges|faces of object X where all|none|boundary|along "Z"|in box (a) to (b)|index n, n`; `inner boundary` / `outer boundary` use `mesh.boundary_loops`'s geometry), gap 1 (a value that names a thing: `to bone "CtrlStart" of object R`,
`to object faceName`, `to nothing`) and gap 2 (`enter edit mode [on object R]`,
`enter pose mode`, `enter object mode`, `enter weight paint mode` ...).

Found and fixed while writing these:

* A variable holding a vector (`location shoulder`) reached Blender as text; the
  backend now converts text like `"0,0,1"` for any numeric-array property.
* Things there is only one of (`toolsettings of scene "Scene"`) and the data of
  an object (`data of object R`) can now be path steps, written without a name.
* Property and operator names used in the scripts were checked against Blender
  5.2.3 (`gpencil_stroke_placement_view3d`, `grease_pencil.layer_add`,
  `grease_pencil.reproject`, the `LINEART_OBJECT` type).

## Reading across the three

* What is left is vector arithmetic (11), and better handling of uneven strokes.
* Rigging still needs 11. Text retopo works: `text.find_cuts`, `text.split_regions`, `text.resample_rim` and `text.fill_pieces` take converted text to all-quad pieces (checked live on E T P K B A M O 8 I). Still weak: strokes of uneven width (K loses one short cut), and very thin pieces get many quads.
