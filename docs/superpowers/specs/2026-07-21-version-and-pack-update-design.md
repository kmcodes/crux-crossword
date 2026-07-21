# Version Display, Pack Updating, and a 10-Puzzle Pack — Design

**Date:** 2026-07-21
**App:** Crux (Flutter crossword player, `app/`)
**Status:** Approved, ready for implementation plan.

## Context

Three related needs surfaced after the first sideload:

1. The bundled puzzle pack has only **1 puzzle** (the pipeline's end-to-end
   test puzzle). We want a real pack of at least **10**.
2. `main.dart` copies the pack to the phone **only on first install**
   (`if (!packFile.existsSync())`). On an update, the old pack is already
   present, so a newer bundled pack is **never copied** — a new 10-puzzle pack
   would not appear. This must be fixed.
3. There is no way to see the app version in-app, so "did the update actually
   install?" is unanswerable. We want the version visible in a nav drawer.

The progress database (solve state) is always separate from the pack and must
never be touched by any of this.

## 1. Ten-puzzle pack (pipeline run, no code change)

The corpus DB already exists at `data/build/corpus.sqlite`. Generate and
validate:

```bash
python -m crossworder.cli generate --count 10 --out data/build/puzzles.sqlite
python -m crossworder.cli validate --pack data/build/puzzles.sqlite
```

Generation is ~30–45s/puzzle (≈5–8 min for 10) and resumable. Then copy the
result into the app assets: `cp data/build/puzzles.sqlite app/assets/puzzles.sqlite`.
No pipeline source changes.

## 2. Pack updating via a bundled version file

**Version marker:** ship `app/assets/pack_version.txt` containing a single
integer, declared as a Flutter asset. Start at **2** (the current 1-puzzle
install is treated as version 1). Bump this integer whenever the bundled pack
is rebuilt.

**Installed-version store:** `ProgressDatabase` gains a generic app-metadata
key-value table:

```sql
CREATE TABLE IF NOT EXISTS meta (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);
```

Added via the existing guarded-migration path (the constructor already runs
`CREATE TABLE IF NOT EXISTS` plus `_addColumnIfMissing`; the new table is
covered by its own `CREATE TABLE IF NOT EXISTS`, so existing installs upgrade
cleanly and in-progress solves are preserved). New methods:
- `int installedPackVersion()` — reads `meta['pack_version']`, returns 0 if absent.
- `void setInstalledPackVersion(int version)` — upserts it.

**Copy decision (pure, testable):** a top-level helper in `main.dart`'s library
(or a small `pack_bootstrap.dart`):

```dart
bool shouldCopyPack({
  required int bundledVersion,
  required int installedVersion,
  required bool packExists,
}) => !packExists || bundledVersion > installedVersion;
```

**`main.dart` flow** (replaces the current `if (!packFile.existsSync())` block):
1. Load the bundled `pack_version.txt` (parse int; on any parse failure treat
   as 1 so a malformed asset still behaves like the original single copy).
2. Open the progress DB early (it holds the installed version). Read
   `installedPackVersion()`.
3. If `shouldCopyPack(...)`, copy `assets/puzzles.sqlite` over the pack file and
   call `setInstalledPackVersion(bundledVersion)`.
4. Open the pack read-only as before.

This copies on first install (packExists false) and whenever the bundled
version is higher — never overwrites progress. Same-version relaunches skip the
copy.

## 3. Version display in a nav drawer

- Add a `Drawer` to `HomeScreen`'s `Scaffold` (`drawer:`). Flutter shows the
  hamburger automatically once a drawer is present.
- Drawer contents: a `DrawerHeader` with "Crux" and a `ListTile` showing
  `Version X.Y.Z`. The version string comes from the running app via
  `package_info_plus` (`PackageInfo.fromPlatform()`), so it reflects the real
  installed version — the whole point of the feature.
- **Testability caveat:** `PackageInfo.fromPlatform()` reads native platform
  info and is not available under headless `flutter test`. So the drawer does
  NOT call it directly. Instead the version string is resolved once at startup
  in `main.dart` and passed into the widget tree (a simple `String appVersion`
  provided via a `Provider<String>` or a constructor arg on `CruxApp`/`HomeScreen`).
  The widget test injects a fake version string; production supplies the real
  one from `PackageInfo`. This keeps the drawer a pure render of an injected
  value.
- **Bump `pubspec.yaml`** `version:` from `0.1.0+1` to `0.2.0+2` for this build.

**New dependency:** `package_info_plus` (used only in `main.dart` to fetch the
version string; the widget layer never imports it).

## Testing (TDD)

- **Progress DB:** `meta` table round-trips (`setInstalledPackVersion` /
  `installedPackVersion`, default 0); migration adds `meta` idempotently to a
  legacy DB created without it, preserving existing rows.
- **`shouldCopyPack`:** unit tests for fresh install (`packExists=false` → true),
  newer bundle (`bundled>installed` → true), same version (→ false), older/equal
  with pack present (→ false).
- **Drawer:** widget test opens the drawer and finds the injected version string
  (e.g. `Version 9.9.9`).
- **Pack:** validated by the pipeline `validate` command (10 puzzles, every clue
  matches the solution grid).

## Out of scope

- Over-the-air pack downloads (packs ship in the APK).
- Migrating or transforming progress when the pack changes (progress is keyed by
  puzzle id; new packs add ids, existing ones are stable within a rebuild).
- Any change to the pipeline source.

## Note on the reported "lock doesn't work"

Investigated: the assist toggle IS wired (`solve_screen.dart:101-103`) and off
by default. The lock only engages after tapping the padlock icon and completing
a word correctly. No code fix needed. The version display added here lets the
user confirm future updates actually install.
