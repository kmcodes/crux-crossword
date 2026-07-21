import 'package:crux/data/pack_database.dart';
import 'package:crux/data/progress_database.dart';
import 'package:crux/providers/solve_provider.dart';
import 'package:crux/screens/solve/solve_screen.dart';
import 'package:crux/screens/solve/widgets/grid_view.dart';
import 'package:crux/screens/solve/widgets/keyboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

Widget _wrap(SolveProvider solve) => MaterialApp(
      home: ChangeNotifierProvider.value(value: solve, child: const SolveScreen()),
    );

void main() {
  late PackDatabase pack;
  late ProgressDatabase progress;
  late SolveProvider solve;

  setUp(() {
    pack = PackDatabase.open('assets/puzzles.sqlite');
    progress = ProgressDatabase.inMemory();
    solve = SolveProvider(pack: pack, progress: progress)
      ..open(pack.allPuzzles().first.id);
  });

  // SolveScreen.dispose() writes the final elapsed time, and that runs when the
  // widget tree is finalized *after* the test body. Pump an empty widget first
  // so dispose() completes while the databases are still open.
  tearDown(() async {
    pack.dispose();
    progress.dispose();
  });

  testWidgets('renders the grid, a clue, and the keyboard', (tester) async {
    await tester.pumpWidget(_wrap(solve));
    expect(find.byType(CrosswordGrid), findsOneWidget);
    expect(find.byType(CrosswordKeyboard), findsOneWidget);
    // ClueBar renders number, direction, and text as one string
    // (e.g. "1A  Venezuela is in it"), so match on a substring.
    expect(find.textContaining(solve.currentClue!.text), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('tapping a keyboard letter enters it', (tester) async {
    await tester.pumpWidget(_wrap(solve));
    final cell = solve.selectedCell;

    await tester.tap(find.widgetWithText(InkWell, 'A').first);
    await tester.pumpAndSettle();

    expect(solve.entries[cell], 'A');

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shows completion percentage in the app bar', (tester) async {
    await tester.pumpWidget(_wrap(solve));
    expect(find.textContaining('%'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('tapping a grid cell selects it', (tester) async {
    await tester.pumpWidget(_wrap(solve));

    final puzzle = solve.puzzle!;
    final initial = solve.selectedCell;

    // Find a non-black cell distinct from the initial selection so the
    // assertion actually exercises the tap → cell mapping.
    int? target;
    for (var i = puzzle.grid.length - 1; i >= 0; i--) {
      if (!puzzle.isBlack(i) && i != initial) {
        target = i;
        break;
      }
    }
    expect(target, isNotNull, reason: 'puzzle needs a second fillable cell');

    final row = target! ~/ puzzle.size;
    final col = target % puzzle.size;

    final gridRect = tester.getRect(find.byType(CrosswordGrid));
    final side = gridRect.shortestSide;
    final cellSize = side / puzzle.size;
    final tapOffset = gridRect.topLeft +
        Offset((col + 0.5) * cellSize, (row + 0.5) * cellSize);

    await tester.tapAt(tapOffset);
    await tester.pumpAndSettle();

    expect(solve.selectedCell, target);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('assist toggle flips assist mode', (tester) async {
    await tester.pumpWidget(_wrap(solve));
    expect(solve.assistMode, isFalse);

    // The assist action shows a lock icon; tap it.
    await tester.tap(find.byIcon(Icons.lock_open_outlined));
    await tester.pumpAndSettle();

    expect(solve.assistMode, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the correct-word flash fades back to zero after it fires',
      (tester) async {
    await tester.pumpWidget(_wrap(solve));

    final puzzle = solve.puzzle!;
    solve.setAssistMode(true);

    // Fill the across clue at the first fillable cell correctly, which locks
    // the word and triggers the flash.
    final clue = solve.geometry!.clueAt(solve.selectedCell, across: true)!;
    for (final cell in clue.cells(puzzle.size)) {
      solve.selectCell(cell);
      solve.typeLetter(puzzle.solution[cell]);
    }

    // One frame to let build() schedule the flash, then run the animation to
    // completion.
    await tester.pump();
    await tester.pumpAndSettle();

    // After the pulse settles, no cell should still be tinted — flashValue
    // must be back at 0. (Bug: forward() alone holds at 1.0 forever, leaving
    // the last-locked word stuck with a green fill.)
    final grid = tester.widget<CrosswordGrid>(find.byType(CrosswordGrid));
    expect(grid.flashValue, 0.0);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
