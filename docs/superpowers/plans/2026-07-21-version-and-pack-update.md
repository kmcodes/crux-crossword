# Version Display, Pack Updating, and 10-Puzzle Pack Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship a 10-puzzle pack, make the app re-copy an updated bundled pack (not just on first install), and show the app version in a home-screen nav drawer.

**Architecture:** Bundle a `pack_version.txt` integer beside the pack; store the installed version in a new `meta` key-value table in the progress DB; on launch copy the pack when the bundled version is newer (or the pack is missing). Resolve the app version once in `main.dart` via `package_info_plus` and inject it into the widget tree so the drawer is a pure render (tests inject a fake).

**Tech Stack:** Flutter 3.41.6 / Dart 3.11.4, `sqlite3`, `provider`, new dep `package_info_plus`. Python pipeline (`crossworder.cli`) for the pack.

**Spec:** `docs/superpowers/specs/2026-07-21-version-and-pack-update-design.md`

## Global Constraints

- Flutter 3.41.6, Dart SDK `>=3.11.0 <4.0.0`. App name/title: **Crux**.
- Fully offline; no network calls.
- Pack DB opened **read-only**; all writes to the separate `progress.sqlite`. The pack file may be **overwritten** on launch when a newer bundled pack ships, but `progress.sqlite` is NEVER touched by pack updates.
- Progress DB migrations must be guarded/idempotent so existing installs upgrade without losing in-progress solves (follow the existing `CREATE TABLE IF NOT EXISTS` + `_addColumnIfMissing` pattern).
- `const` where possible; business logic in providers/helpers not widgets; check `mounted` after async gaps; no `print` (use `debugPrint`).
- The version string shown in the drawer comes from an injected value, NOT a direct `PackageInfo.fromPlatform()` call inside a widget (that call is unavailable under headless `flutter test`).
- Verify with `flutter test` only (from `app/`). Do NOT run `flutter build` (toolchain not verified in this environment). `flutter analyze` must be clean.

## File structure

```
data/build/puzzles.sqlite                # regenerated: 10 puzzles (Task 1)
app/assets/puzzles.sqlite                # copy of the 10-puzzle pack (Task 1)
app/assets/pack_version.txt              # bundled pack version int, "2" (Task 1)
app/pubspec.yaml                         # declare pack_version.txt asset; add package_info_plus; bump version (Tasks 1,3,4)
app/lib/data/progress_database.dart      # + meta table, installedPackVersion/setInstalledPackVersion (Task 2)
app/lib/data/pack_bootstrap.dart         # shouldCopyPack pure helper (Task 3)
app/lib/main.dart                        # version-aware pack copy + resolve app version + inject (Task 3)
app/lib/app.dart                         # CruxApp takes appVersion, passes to router/home (Task 4)
app/lib/router.dart                      # pass appVersion to HomeScreen (Task 4)
app/lib/screens/home/home_screen.dart    # Drawer showing the injected version (Task 4)
app/test/progress_database_test.dart     # + meta round-trip + migration (Task 2)
app/test/pack_bootstrap_test.dart        # shouldCopyPack cases (Task 3)
app/test/home_screen_test.dart           # drawer shows version (Task 4)
```

---

### Task 1: Generate and bundle a 10-puzzle pack

**Files:**
- Regenerate: `data/build/puzzles.sqlite`
- Copy to: `app/assets/puzzles.sqlite`
- Create: `app/assets/pack_version.txt`
- Modify: `app/pubspec.yaml` (declare the new asset)

No unit test code here — the pack is validated by the pipeline's own `validate`
command. This task's deliverable is a validated 10-puzzle pack in assets.

- [ ] **Step 1: Generate the pack**

From the repo root (corpus DB already exists at `data/build/corpus.sqlite`):

```bash
cd /home/kmcodes/dev/projects/crossworder
python -m crossworder.cli generate --count 10 --out data/build/puzzles.sqlite
```

Generation is ~30–45s/puzzle and resumable, so ~5–8 minutes. If it is
interrupted, re-running the same command resumes. Expected: it finishes having
written 10 puzzles.

- [ ] **Step 2: Validate the pack**

```bash
python -m crossworder.cli validate --pack data/build/puzzles.sqlite
```

Expected: reports the pack is valid (every clue matches the solution grid, no
structural errors). Confirm the puzzle count is 10:

```bash
python3 -c "import sqlite3; print(sqlite3.connect('data/build/puzzles.sqlite').execute('SELECT COUNT(*) FROM puzzles').fetchone()[0])"
```
Expected output: `10`.

- [ ] **Step 3: Copy the pack into assets and create the version file**

```bash
cp data/build/puzzles.sqlite app/assets/puzzles.sqlite
printf '2' > app/assets/pack_version.txt
```

(`2` because the current install is treated as version 1; bumping to 2 triggers
the re-copy on existing installs.)

- [ ] **Step 4: Declare the version file as an asset**

In `app/pubspec.yaml`, under `flutter: assets:`, add `pack_version.txt` next to
the existing pack asset. The block should read:

```yaml
  assets:
    - assets/puzzles.sqlite
    - assets/pack_version.txt
```

- [ ] **Step 5: Confirm the app still builds its test suite**

The pack changed but no code did; existing tests that open `assets/puzzles.sqlite`
(they use `allPuzzles().first`) still pass against a 10-puzzle pack.

Run: `cd app && flutter test`
Expected: full suite passes (same test count as before — 47).

- [ ] **Step 6: Commit**

```bash
git add data/build/puzzles.sqlite app/assets/puzzles.sqlite app/assets/pack_version.txt app/pubspec.yaml
git commit -m "feat: generate 10-puzzle pack and bundle a pack version file"
```

---

### Task 2: Progress DB — meta table and installed-pack-version accessors

**Files:**
- Modify: `app/lib/data/progress_database.dart`
- Test: `app/test/progress_database_test.dart`

**Interfaces:**
- Consumes: existing `ProgressDatabase` (constructor migration pattern, `_touch`).
- Produces:
  - `int installedPackVersion()` — reads `meta['pack_version']`, returns 0 if absent.
  - `void setInstalledPackVersion(int version)` — upserts it.

- [ ] **Step 1: Write the failing tests**

Append to `app/test/progress_database_test.dart` (inside `main()`, after the last test):

```dart
  test('installed pack version defaults to 0 and round-trips', () {
    expect(progress.installedPackVersion(), 0);
    progress.setInstalledPackVersion(2);
    expect(progress.installedPackVersion(), 2);
    progress.setInstalledPackVersion(5);
    expect(progress.installedPackVersion(), 5);
  });

  test('migrates a legacy DB missing the meta table', () {
    final dir = Directory.systemTemp.createTempSync('crux_meta_migrate');
    final path = p.join(dir.path, 'legacy.sqlite');
    final legacy = sqlite3.open(path);
    // Old schema: progress + puzzle_state only, no meta table.
    legacy.execute('''
      CREATE TABLE progress (
        puzzle_id  INTEGER NOT NULL,
        cell_index INTEGER NOT NULL,
        letter     TEXT    NOT NULL,
        pencil     INTEGER NOT NULL DEFAULT 0,
        locked     INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (puzzle_id, cell_index)
      );
      CREATE TABLE puzzle_state (
        puzzle_id       INTEGER PRIMARY KEY,
        elapsed_seconds INTEGER NOT NULL DEFAULT 0,
        last_played     TEXT    NOT NULL,
        completed_at    TEXT,
        assist          INTEGER NOT NULL DEFAULT 0
      );
    ''');
    legacy.execute(
      "INSERT INTO progress (puzzle_id, cell_index, letter) VALUES (1, 0, 'T')",
    );
    legacy.close();

    final migrated = ProgressDatabase.openAt(path);
    expect(migrated.entriesFor(1), {0: 'T'});        // old data survives
    expect(migrated.installedPackVersion(), 0);       // new table, default
    migrated.setInstalledPackVersion(3);
    expect(migrated.installedPackVersion(), 3);
    migrated.dispose();

    dir.deleteSync(recursive: true);
  });
```

(The `dart:io`, `path`, and `sqlite3` imports were already added to this file in
the flash-and-lock work; if absent, add them.)

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd app && flutter test test/progress_database_test.dart`
Expected: FAIL — `installedPackVersion`/`setInstalledPackVersion` undefined.

- [ ] **Step 3: Add the meta table to the constructor**

In `app/lib/data/progress_database.dart`, add a third `CREATE TABLE IF NOT EXISTS`
inside the existing constructor `_db.execute('''...''')` block (after
`puzzle_state`):

```dart
      CREATE TABLE IF NOT EXISTS meta (
        key   TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
```

The `CREATE TABLE IF NOT EXISTS` covers both new DBs and legacy DBs missing the
table — no `ALTER` needed for a brand-new table, and it runs on every open so
existing installs gain it idempotently.

- [ ] **Step 4: Add the accessor methods**

Add to the class (e.g. after `lockedCellsFor` / the assist methods):

```dart
  int installedPackVersion() {
    final rows = _db.select(
      "SELECT value FROM meta WHERE key = 'pack_version'",
    );
    if (rows.isEmpty) return 0;
    return int.tryParse(rows.first['value'] as String) ?? 0;
  }

  void setInstalledPackVersion(int version) {
    _db.execute(
      "INSERT INTO meta (key, value) VALUES ('pack_version', ?) "
      "ON CONFLICT(key) DO UPDATE SET value = excluded.value",
      ['$version'],
    );
  }
```

- [ ] **Step 5: Run tests to verify they pass**

Run: `cd app && flutter test test/progress_database_test.dart`
Expected: PASS (existing tests plus the 2 new ones).

- [ ] **Step 6: Run analyze and commit**

Run: `cd app && flutter analyze` — expect `No issues found!`.

```bash
git add app/lib/data/progress_database.dart app/test/progress_database_test.dart
git commit -m "feat: progress DB meta table and installed pack version"
```

---

### Task 3: Pack bootstrap helper and version-aware main.dart

**Files:**
- Create: `app/lib/data/pack_bootstrap.dart`
- Modify: `app/lib/main.dart`
- Modify: `app/pubspec.yaml` (add `package_info_plus`)
- Test: `app/test/pack_bootstrap_test.dart`

**Interfaces:**
- Consumes: `ProgressDatabase.installedPackVersion/setInstalledPackVersion` (Task 2).
- Produces:
  - `bool shouldCopyPack({required int bundledVersion, required int installedVersion, required bool packExists})`
  - `main.dart` resolves a `String appVersion` and passes it to `CruxApp(appVersion: ...)` (consumed in Task 4).

- [ ] **Step 1: Write the failing test for the helper**

`app/test/pack_bootstrap_test.dart`:

```dart
import 'package:crux/data/pack_bootstrap.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('copies when the pack file is missing, regardless of version', () {
    expect(
      shouldCopyPack(bundledVersion: 2, installedVersion: 2, packExists: false),
      isTrue,
    );
  });

  test('copies when the bundled version is newer', () {
    expect(
      shouldCopyPack(bundledVersion: 2, installedVersion: 1, packExists: true),
      isTrue,
    );
  });

  test('does not copy when versions match and the pack exists', () {
    expect(
      shouldCopyPack(bundledVersion: 2, installedVersion: 2, packExists: true),
      isFalse,
    );
  });

  test('does not copy when the installed version is newer', () {
    expect(
      shouldCopyPack(bundledVersion: 2, installedVersion: 3, packExists: true),
      isFalse,
    );
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd app && flutter test test/pack_bootstrap_test.dart`
Expected: FAIL — `pack_bootstrap.dart` / `shouldCopyPack` does not exist.

- [ ] **Step 3: Implement the helper**

`app/lib/data/pack_bootstrap.dart`:

```dart
/// Decides whether the bundled puzzle pack should be copied over the installed
/// copy. Copies on first install (no pack file yet) or whenever the bundled
/// pack is a newer version than the one last installed. Never considers the
/// progress database — that is always separate and untouched.
bool shouldCopyPack({
  required int bundledVersion,
  required int installedVersion,
  required bool packExists,
}) =>
    !packExists || bundledVersion > installedVersion;
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd app && flutter test test/pack_bootstrap_test.dart`
Expected: PASS (4 tests).

- [ ] **Step 5: Add the `package_info_plus` dependency**

```bash
cd app && flutter pub add package_info_plus
```

Expected: adds `package_info_plus` to `pubspec.yaml` dependencies and resolves.

- [ ] **Step 6: Rewrite main.dart to be version-aware and resolve the app version**

Replace the body of `app/lib/main.dart` with the following. Changes: open the
progress DB before the copy (it holds the installed version), read the bundled
`pack_version.txt`, use `shouldCopyPack`, record the new version after copying,
resolve the app version via `PackageInfo`, and pass it into `CruxApp`.

```dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/pack_bootstrap.dart';
import 'data/pack_database.dart';
import 'data/progress_database.dart';
import 'providers/library_provider.dart';
import 'providers/solve_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final documents = await getApplicationDocumentsDirectory();
  final packPath = p.join(documents.path, 'puzzles.sqlite');

  final progress =
      ProgressDatabase.openAt(p.join(documents.path, 'progress.sqlite'));

  // Copy the bundled pack out (sqlite3 cannot read the asset bundle directly)
  // on first install or whenever a newer pack ships. Progress lives in its own
  // file and is never overwritten by this.
  final bundledVersion = await _bundledPackVersion();
  final packFile = File(packPath);
  if (shouldCopyPack(
    bundledVersion: bundledVersion,
    installedVersion: progress.installedPackVersion(),
    packExists: packFile.existsSync(),
  )) {
    final bytes = await rootBundle.load('assets/puzzles.sqlite');
    await packFile.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
    progress.setInstalledPackVersion(bundledVersion);
  }

  final pack = PackDatabase.open(packPath);

  final info = await PackageInfo.fromPlatform();
  final appVersion = info.version;

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => LibraryProvider(pack: pack, progress: progress),
        ),
        ChangeNotifierProvider(
          create: (_) => SolveProvider(pack: pack, progress: progress),
        ),
      ],
      child: CruxApp(appVersion: appVersion),
    ),
  );
}

/// Reads the bundled pack version integer. On any read/parse failure, falls
/// back to 1 so a malformed asset behaves like the original copy-once logic.
Future<int> _bundledPackVersion() async {
  try {
    final text = await rootBundle.loadString('assets/pack_version.txt');
    return int.parse(text.trim());
  } catch (_) {
    return 1;
  }
}
```

**Deliberate compile boundary with Task 4:** this `main.dart` constructs
`CruxApp(appVersion: appVersion)`, but `CruxApp` does not gain that parameter
until Task 4. So after this step the app does NOT compile on its own — Task 4
completes it. This is intentional: Task 3's independently-verified deliverable
is the pure `shouldCopyPack` helper (its 4 tests passed at Step 4); the pack-copy
wiring and version resolution are only meaningful once the drawer consumes the
version in Task 4. Do NOT run the full suite or `flutter analyze` at the end of
Task 3 — the incomplete `CruxApp` call is expected. The full-suite + analyze gate
runs at the end of Task 4. Commit Task 3 as-is (Step 7); the reviewer sees the
helper test green and reviews the main.dart wiring by inspection.

- [ ] **Step 7: Commit (knowingly at a shared compile boundary)**

The tree does not fully compile at this commit because `CruxApp` gains its
`appVersion` param in Task 4 — this is expected and correct for this plan; do
NOT revert the `CruxApp(appVersion: appVersion)` call to make it compile. The
`shouldCopyPack` helper test is green, which is Task 3's verified deliverable.

```bash
git add app/lib/data/pack_bootstrap.dart app/test/pack_bootstrap_test.dart app/lib/main.dart app/pubspec.yaml
git commit -m "feat: version-aware pack copy and app version resolution"
```

---

### Task 4: Home drawer showing the app version

**Files:**
- Modify: `app/lib/app.dart`, `app/lib/router.dart`, `app/lib/screens/home/home_screen.dart`
- Modify: `app/pubspec.yaml` (bump `version:`)
- Test: `app/test/home_screen_test.dart`

**Interfaces:**
- Consumes: `appVersion` string from `main.dart` (Task 3).
- Produces: `CruxApp({required String appVersion})`, `HomeScreen({required String appVersion})` rendering a `Drawer` with the version.

- [ ] **Step 1: Thread `appVersion` through app.dart and router.dart**

In `app/lib/app.dart`, give `CruxApp` an `appVersion` field and pass it to the
router:

```dart
class CruxApp extends StatefulWidget {
  const CruxApp({super.key, required this.appVersion});

  final String appVersion;

  @override
  State<CruxApp> createState() => _CruxAppState();
}

class _CruxAppState extends State<CruxApp> {
  late final _router = buildRouter(widget.appVersion);
  ...
}
```

In `app/lib/router.dart`, take the version and pass it to `HomeScreen`:

```dart
GoRouter buildRouter(String appVersion) => GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => HomeScreen(appVersion: appVersion),
          routes: [
            GoRoute(
              path: 'solve/:id',
              builder: (context, state) {
                final id = int.parse(state.pathParameters['id']!);
                context.read<SolveProvider>().open(id);
                return const SolveScreen();
              },
            ),
          ],
        ),
      ],
    );
```

- [ ] **Step 2: Write the failing drawer test**

Append to `app/test/home_screen_test.dart` (inside `main()`, after the last test).
Note the existing `wrap()` builds `const HomeScreen()`; add a version-aware
wrapper for this test:

```dart
  testWidgets('drawer shows the app version', (tester) async {
    library.load();
    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider.value(
          value: library,
          child: const HomeScreen(appVersion: '9.9.9'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open the drawer via the hamburger button.
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();

    expect(find.textContaining('9.9.9'), findsOneWidget);
  });
```

Also update the existing `wrap()` in this file (and any `const HomeScreen()`
usages) to pass a version, since `HomeScreen` now requires it:

```dart
  Widget wrap() => MaterialApp(
        home: ChangeNotifierProvider.value(
          value: library,
          child: const HomeScreen(appVersion: '0.0.0'),
        ),
      );
```

- [ ] **Step 3: Run test to verify it fails**

Run: `cd app && flutter test test/home_screen_test.dart`
Expected: FAIL — `HomeScreen` has no `appVersion` param / no drawer yet.

- [ ] **Step 4: Add the `appVersion` field and drawer to HomeScreen**

In `app/lib/screens/home/home_screen.dart`, add the field to the widget:

```dart
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.appVersion});

  final String appVersion;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}
```

Add a `drawer:` to the `Scaffold` (it already returns
`DefaultTabController(... child: Scaffold(appBar: ...))`). Add after `appBar:`:

```dart
        drawer: Drawer(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              const DrawerHeader(
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Text('Crux', style: TextStyle(fontSize: 28)),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text('Version ${widget.appVersion}'),
              ),
            ],
          ),
        ),
```

- [ ] **Step 5: Run the drawer test to verify it passes**

Run: `cd app && flutter test test/home_screen_test.dart`
Expected: PASS (existing home tests plus the new drawer test).

- [ ] **Step 6: Bump the app version**

In `app/pubspec.yaml`, change:

```yaml
version: 0.1.0+1
```
to:
```yaml
version: 0.2.0+2
```

- [ ] **Step 7: Run the full suite and analyze**

Run: `cd app && flutter test`
Expected: all tests pass across every file (47 prior + 2 meta + 4 bootstrap + 1
drawer = 54; exact count may vary if any file counts shift, report the actual).
Run: `cd app && flutter analyze`
Expected: `No issues found!`.

- [ ] **Step 8: Commit**

```bash
git add app/lib/app.dart app/lib/router.dart app/lib/screens/home/home_screen.dart app/pubspec.yaml app/test/home_screen_test.dart
git commit -m "feat: home drawer showing the app version; bump to 0.2.0"
```

---

### Task 5: Rebuild + manual check (user)

Not automatable here. Rebuild the split APK (`flutter build apk --release
--split-per-abi` with `ANDROID_HOME=/usr/lib/android-sdk`), sideload
`app-arm64-v8a-release.apk`, and confirm: the drawer shows **Version 0.2.0**;
the Library/In Progress lists now show the **10 puzzles**; existing in-progress
solves survived the update.

## Deferred / out of scope

- Over-the-air pack downloads.
- Progress migration/transformation on pack change (progress is keyed by puzzle
  id, stable within a rebuild).
- Any pipeline source change.
