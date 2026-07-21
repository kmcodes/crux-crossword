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
          child: const HomeScreen(),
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
}
