## Unreleased

- D4M: `remove stop words from W` compiles to `W = remove_stopwords(W)` (English).
  Needs the D4M.jl that has `remove_stopwords`. Tests written, not run.

- `name = expr` at the start of a statement means `put expr into name`. `=`
  inside an expression still compares. Tests written, not run.
- D4M: `out = W` and `put W into out` copy an array (Julia `out = W`). Before,
  they failed with "unknown variable". Tests written, not run.

- D4M: `put the words of column "x" of A into W` compiles to D4M.jl's new
  `words2col(A[:, "x,"])` (rows stay rows; each word of 4+ letters becomes a
  `word|w` column, value 1). Column only. Needs the D4M.jl that has `words2col`.
  Tests written, not run (no Dart SDK where this was done).

- D4M: `select from A where row|col <test> [and ...] into B` (tests: `is`,
  `startsWith`, `endsWith`, `contains`, `between ... and ...`; one per axis) and
  `put the sum of A by col|row into T`. New `CommandParser.operand()` reads a
  value without taking `and` / `is` / `contains` as operators. Tests written,
  not run (no Dart SDK where this was done).

## 0.1.0

- Initial scaffold: package layout, CLI stub, one test.
