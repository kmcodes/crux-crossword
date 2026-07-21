# Flash-and-Lock Correct Words — Design

**Date:** 2026-07-21
**App:** Crux (Flutter crossword player, `app/`)
**Status:** Approved, ready for implementation plan.

## Context

Crux ships hard, NYT-difficulty puzzles. Solvers want a light assist: when a
word is entered correctly, confirm it and take it off the board so guessing
gets a little easier. This adds an **assist mode** that, when on, flashes a
correct word green and locks its cells (read-only). It is a solving aid, so it
is **off by default** — hard mode stays the intended default experience, and a
future global hard-mode toggle can force it off.

## Key insight that makes "lock" safe

A cell's solution letter is a single fixed value, identical whether read across
or down. So if a letter equals the solution, it is correct for **both** words
through that cell. Locking a cell can therefore never trap a still-needed fix:
any crossing letter that must still change was wrong to begin with, is not part
of a fully-correct word, and so is never locked. The lock rule reduces to:
**a cell is lockable iff its entered letter equals the solution.** In practice
we lock the cells of a word the moment that whole word is complete and correct.

## Behavior

- **Assist ON**, and a fully-filled word matches its answer → each cell of that
  word flashes green once (~350ms single pulse), then rests as **locked**.
- **Locked resting appearance:** letter only — drawn in a distinct locked color
  (a green/tertiary tone), no background tint. Background stays normal so the
  selection and highlight fills still read clearly.
- **Locked = read-only.** `typeLetter` on a locked cell writes nothing but the
  cursor still advances (so you can type "through" a locked crossing letter).
  `backspace` will not clear a locked cell.
- **Locks are permanent once earned.** Toggling assist OFF stops new
  flashing/locking but leaves existing locks in place.
- **Persistence:** locks and the assist flag are solve state — they survive
  leaving the puzzle and app restart, loading on `open()` like letters do.

## Data model (progress DB — `app/lib/data/progress_database.dart`)

Reuse the existing per-cell `progress` table and per-puzzle `puzzle_state`
table; add two columns, mirroring the existing `pencil` column pattern.

- `progress.locked INTEGER NOT NULL DEFAULT 0` — per-cell lock flag.
- `puzzle_state.assist INTEGER NOT NULL DEFAULT 0` — per-puzzle assist flag.

**Migration (load-bearing — the phone already has a `progress.sqlite` without
these columns):** after the existing `CREATE TABLE IF NOT EXISTS`, run
idempotent guarded `ALTER TABLE ... ADD COLUMN` statements. SQLite has no
`ADD COLUMN IF NOT EXISTS`, so guard by inspecting `PRAGMA table_info(...)` and
only ALTER when the column is absent. Both new columns default 0, so existing
rows upgrade cleanly (no locks, assist off) and in-progress solves are
preserved.

New/changed methods:
- `setLetter(..., {pencil, locked})` — extend to persist `locked` (default
  false). Existing callers keep working.
- `lockCells(int puzzleId, Set<int> cells)` — set `locked = 1` for the given
  cells of a puzzle (only affects rows that already exist, i.e. filled cells).
- `Set<int> lockedCellsFor(int puzzleId)` — cells with `locked = 1`.
- `setAssist(int puzzleId, bool on)` / `bool assistFor(int puzzleId)` — via
  `puzzle_state` (uses `_touch` to ensure the row exists).

`clearLetter` on a locked cell: the provider guards this so it is never called
for a locked cell; no DB-level change needed.

## Provider (`app/lib/providers/solve_provider.dart`)

- Add `Set<int> _lockedCells` and `bool _assistMode`, loaded in `open()` via
  `lockedCellsFor` / `assistFor`. Expose `Set<int> get lockedCells`
  (unmodifiable) and `bool get assistMode`.
- Add `void setAssistMode(bool)` — persists via `setAssist`, `notifyListeners`.
- `typeLetter`: if `_lockedCells.contains(_selectedCell)`, do not modify entries
  or persist a letter — but still advance the cursor and `notifyListeners`.
  Otherwise behave as today, then **if `_assistMode`**: check the across clue
  and the down clue covering the just-filled cell; for each that is now fully
  filled and equals its answer, add its cells to `_lockedCells`, persist with
  `lockCells`, and record them in a `Set<int> _justLocked` exposed as
  `Set<int> get justLocked` so the UI can flash them. `_justLocked` is cleared
  at the start of each `typeLetter`.
- `backspace`: if `_selectedCell` (or the previous cell it would clear) is
  locked, skip the clear for that cell (no-op on content); cursor movement rules
  otherwise unchanged.
- Correctness check helper: compare `clue.cells(puzzle.size)` mapped through
  `_entries` against `clue.answer`; only when every cell is present and the
  joined string equals the answer. Reuses existing `Clue.cells` + `answer`.

## UI

**Grid painter (`app/lib/screens/solve/widgets/grid_view.dart`)**
- `CrosswordGrid` / `_GridPainter` gain `Set<int> lockedCells`,
  `Set<int> flashingCells`, and `double flashValue` (0→1).
- Locked cells: draw the letter in `theme.colorScheme.tertiary` (or a defined
  locked color) instead of `onSurface`; no background change.
- Flashing cells: overlay a green fill lerped by `flashValue`
  (`Color.lerp(base, green, curvedValue)`) so the pulse rises and eases out.
- `shouldRepaint` also compares `lockedCells`, `flashingCells`, `flashValue`.

**Solve screen (`app/lib/screens/solve/solve_screen.dart`)**
- Convert to hold an `AnimationController` (~350ms, single forward run) and a
  transient `Set<int> _flashing`. On build, read `solve.justLocked`; when
  non-empty and not already animating for that set, set `_flashing` and run the
  controller once; clear `_flashing` on completion. (Drive the flash from the
  provider's `justLocked` via a listener or a post-frame check — no pixel
  assertions in tests; the controller value is pumped instead.)
- Pass `lockedCells`, `_flashing`, and `controller.value` into `CrosswordGrid`.
- Add a second AppBar action beside pencil: a lock/shield icon
  (`Icons.lock` / `Icons.lock_open_outlined`), filled when assist on,
  `onPressed: () => solve.setAssistMode(!solve.assistMode)`.

## Testing (TDD)

- **Progress DB:** `locked` and `assist` columns round-trip
  (`lockCells`/`lockedCellsFor`, `setAssist`/`assistFor`); migration adds
  columns idempotently to a DB created without them and preserves existing rows.
- **Provider (real pack):** filling a word correctly with assist ON locks
  exactly that word's cells and reports them in `justLocked`; assist OFF locks
  nothing and `justLocked` stays empty; `typeLetter`/`backspace` on a locked
  cell leaves content unchanged but cursor still moves; `lockedCells` survive an
  `open()` reload; `setAssistMode(false)` leaves `lockedCells` unchanged.
- **Widget:** the assist AppBar action toggles `assistMode`; a puzzle with a
  locked cell renders (smoke); flash verified by pumping the controller, not by
  asserting pixel color.

## Out of scope

- Global hard-mode toggle (future; this feature's off-by-default assist is the
  hook for it).
- Any check/reveal tools beyond flash-and-lock.
- Unlocking UI (locks are permanent by design).
