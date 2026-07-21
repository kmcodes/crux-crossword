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

### Dictionary / segmenter options (researched 2026-07-21)

All three below are pure-Python, **fully offline** (bundled data, no network),
and permissively licensed — so any fits the offline constraint.

| Library | License | Model | Notes for our use |
|---|---|---|---|
| **wordsegment** (RECOMMENDED) | Apache-2.0 | unigram **+ bigram** (Google Trillion-Word Corpus; 333k unigrams, 250k bigrams, bundled `unigrams.txt`/`bigrams.txt`) | Bigram context makes phrase splits like `STOP AND THINK` more accurate — the right bias for crossword fills. **Caveat: hard 24-char limit** (corpus excludes words >24 chars). Our answers are ≤~15, so fine. API: `from wordsegment import load, segment; load(); segment('stopandthink')`. `load()` is once-per-process (reads data from disk). |
| **wordninja** | MIT | unigram only (English Wikipedia freq, gzip bundled) | Simpler, MIT, no length limit, ~7ms even on huge strings, supports custom `LanguageModel('my_lang.txt.gz')`. Unigram-only → slightly worse on ambiguous phrase boundaries than wordsegment's bigrams. API: `wordninja.split('stopandthink')`. |
| symspellpy `word_segmentation` | MIT | needs a supplied frequency dict | More setup (must provide/ship a dictionary file); edit-distance oriented. Overkill here. |

**Recommendation:** start with **wordsegment** (bigram accuracy on phrases,
Apache-2.0, tiny API). Fall back to / cross-check with **wordninja** on
disagreements. Consider seeding a custom frequency model from OUR own corpus
answers so crossword-common fill (proper nouns, `OREO`, `ERA`, partials) scores
sensibly.

**Segmentation is a HINT, not truth** — it will mis-split proper nouns,
apostrophe-dropped phrases (`SAYITAINTSO`), and obscure fill. Design the
pipeline step so the split is:
- stored per-clue (e.g. `enumeration` = `"4,2"` or the spaced form), and
- overridable / correctable (a manual allow-list or a confidence threshold
  below which we show only the total length `(11)` instead of a wrong split).

**Rough shape of the work:**
1. Pipeline: add `wordsegment` dep; after answers are chosen, segment each and
   store `enumeration` (comma lengths) + maybe `spaced_answer`. Gate on a
   confidence/score so low-confidence splits fall back to total length.
2. Pack schema: `puzzle_clues.enumeration TEXT` (nullable).
3. Rebuild pack (bump `pack_version.txt` so installs re-copy).
4. App: clue bar shows the enumeration when present, else nothing (or `(N)`).

**Cheaper fallback (no segmentation needed):** show only the total answer
length, e.g. `(11)`, computed from `clue.length` — an app-only change, fully
offline, but weaker than a real enumeration.

**Note:** multi-word answers already *work* today — they fill as continuous
letters, standard crossword convention. This is purely an optional solving aid.
