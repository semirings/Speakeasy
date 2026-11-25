# What the three target scripts need that S does not have yet

Scripts: `hose_limb.spk`, `gp_face.spk`, `text_grid.spk`. A line ending
`-- GAP n` is written in the syntax we would like. Everything else runs today
(`test/targets_test.dart` parses it with the standard registry).

| # | Gap | Seen in | Proposed form | Where it lives |
|---|-----|---------|---------------|----------------|
| 3 | Selecting mesh elements by rule | hose, text | `select edges\|vertices\|faces of object X where <rule>`; rules: `all`, `none`, `boundary`, `inner boundary`, `loop across "Z"`, `in box (a) to (b)`, `index n` | Blender extension; the rules are vocabulary, the backend runs them with bmesh |
| 4 | A list of points (a stroke, a curve) | gp | `draw stroke through (p), (p), ... on layer "L" of object X [with radius r]`: a variable-length list of vectors | Blender extension (new area: drawing) |
| 6 | Calling a named routine | text | `call routine "text.resample_rim" on object X with count n`: algorithmic work (resample, pair, order) is a registered Python function, never a command | extension + backend routine table |
| 7 | Reading Blender back | text | `get the vertex count of object X into n`: an expression form `the <property> of <path>` that returns a value | needs an expression hook in the registry (base.ebnf already lists THEFUNC / PROPERTY as extension points) |
| 11 | Vector arithmetic | hose | `shoulder + (0, 0, 0.3)`: `+` on vectors, component-wise | base language (or avoid: compute three numbers) |

Done since: gap 1 (a value that names a thing: `to bone "CtrlStart" of object R`,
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

* Gaps 3 and 6 are the same thing from two directions: Blender work that
  depends on *selection* or on *algorithms*. Commands cover the state (3); the
  algorithms are routines (6).
* Rigging still needs 3 and 11. Grease Pencil needs 4. Text retopo needs 3, 6 and
  7. Only 4 and 6 are subject-specific.
