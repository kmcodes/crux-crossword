# Crux — To-Do / Backlog

## Multi-word answer enumeration hint ("(4,2)" style)

**Goal:** show the solver that an answer is multiple words — ideally the
newspaper-style enumeration like `(4,2)` for a "lean on"-type answer, or at
minimum a total letter count `(6)`.

**Status:** deferred — the hard part is data, not UI.

**Key finding (investigated 2026-07-21):** word boundaries do NOT exist
anywhere in the current data. Verified across every layer:
- App pack (`app/assets/puzzles.sqlite`): answers are bare caps, no spaces
  (`LEANON`, `SAYITAINTSO`). 0/804 clues have a space.
- Corpus (`data/build/corpus.sqlite`): `clues.answer` / `words.answer` are
  bare caps.
- Raw wordlists (`data/raw/*.dict`): run-together, e.g. `CLEANONESCLOCK;46`.
- Raw xd puzzles (`data/raw/puzzles/**/*.xd`): the actual published puzzles
  store answers as run-together caps too (`STOPANDTHINK`, `WHATSTHERUSH`,
  `TAKEABREAK`). The xd format is grid-oriented (one letter per cell) and
  never encodes word breaks.

So a true `(4,2)` enumeration cannot be computed from existing data.

**Only viable path to real enumeration:** a build-time word-segmentation step
that splits run-together answers using an offline dictionary (e.g.
`STOPANDTHINK` -> `STOP AND THINK`). Challenges:
- Ambiguous segmentation (`CLEANONESCLOCK`, `SAYITAINTSO` with the apostrophe
  gone) — needs a scored/greedy segmenter + a good word-frequency dictionary.
- Belongs in the pipeline (adds an `enumeration` column to `puzzle_clues`),
  then the app shows it in the clue bar. Requires a pack rebuild.
- Keep it offline (no network) to preserve the app's design constraint.

**Cheaper fallback (no segmentation needed):** show only the total answer
length, e.g. `(11)`, computed from `clue.length` — an app-only change, fully
offline, but weaker than a real enumeration.

**Note:** multi-word answers already *work* today — they fill as continuous
letters, standard crossword convention. This is purely an optional solving aid.
