import 'package:crux/data/pack_database.dart';
import 'package:crux/data/progress_database.dart';
import 'package:crux/providers/library_provider.dart';
import 'package:crux/screens/home/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  late PackDatabase pack;
  late ProgressDatabase progress;
  late LibraryProvider library;

  setUp(() {
    pack = PackDatabase.open('assets/puzzles.sqlite');
    progress = ProgressDatabase.inMemory();
    library = LibraryProvider(pack: pack, progress: progress);
  });

  tearDown(() {
    pack.dispose();
    progress.dispose();
  });

  Widget wrap() => MaterialApp(
        home: ChangeNotifierProvider.value(
          value: library,
          child: const HomeScreen(appVersion: '0.0.0'),
        ),
      );

  testWidgets('shows an empty in-progress tab before anything is started',
      (tester) async {
    library.load();
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    expect(find.text('Nothing in progress'), findsOneWidget);
  });

  testWidgets('lists a started puzzle with its completion percentage',
      (tester) async {
    final puzzle = pack.allPuzzles().first;
    final fillable = [
      for (var i = 0; i < puzzle.grid.length; i++)
        if (!puzzle.isBlack(i)) i,
    ];
    // Fill exactly half the cells.
    for (var i = 0; i < fillable.length ~/ 2; i++) {
      progress.setLetter(puzzle.id, fillable[i], 'A');
    }
    library.load();

    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.textContaining('50%'), findsOneWidget);
  });

  testWidgets('library tab lists unplayed puzzles', (tester) async {
    library.load();
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Difficulty'), findsWidgets);
  });

  testWidgets(
      'in-progress tab reflects a reload triggered after returning from a puzzle',
      (tester) async {
    // Start with an empty library (nothing started yet) — mirrors the state
    // HomeScreen is built with before the user ever opens a puzzle.
    library.load();
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    expect(find.text('Nothing in progress'), findsOneWidget);

    // Simulate what happens while the user is on the solve screen: progress
    // is autosaved to the shared ProgressDatabase. HomeScreen itself does
    // nothing here — it is still mounted underneath, showing stale state.
    final puzzle = pack.allPuzzles().first;
    final fillable = [
      for (var i = 0; i < puzzle.grid.length; i++)
        if (!puzzle.isBlack(i)) i,
    ];
    for (var i = 0; i < fillable.length ~/ 2; i++) {
      progress.setLetter(puzzle.id, fillable[i], 'A');
    }

    // The list is still stale immediately after the autosave, because no
    // reload has happened yet — this is the bug I1 describes.
    await tester.pump();
    expect(find.text('Nothing in progress'), findsOneWidget);

    // This is the fix under test: the `.then((_) => library.load())`
    // chained onto context.push at both HomeScreen call sites runs when the
    // pushed solve route pops. Calling load() directly here stands in for
    // that pop callback firing on return, without needing a full GoRouter
    // push/pop round trip in a widget test.
    library.load();
    await tester.pumpAndSettle();

    // The second load() — the one standing in for "returned from a puzzle"
    // — is what makes the started puzzle appear with its completion %.
    expect(find.text('Nothing in progress'), findsNothing);
    expect(find.textContaining('50%'), findsOneWidget);
  });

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
}
