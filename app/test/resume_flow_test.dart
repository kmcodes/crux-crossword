import 'package:crux/data/pack_database.dart';
import 'package:crux/data/progress_database.dart';
import 'package:crux/providers/library_provider.dart';
import 'package:crux/providers/solve_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('leave a puzzle, see it in progress, resume it', () {
    final pack = PackDatabase.open('assets/puzzles.sqlite');
    final progress = ProgressDatabase.inMemory();
    final puzzle = pack.allPuzzles().first;

    // Start solving, type 10 correct letters, then walk away.
    final solve = SolveProvider(pack: pack, progress: progress)..open(puzzle.id);
    var typed = 0;
    for (var i = 0; i < puzzle.grid.length && typed < 10; i++) {
      if (puzzle.isBlack(i)) continue;
      solve.selectCell(i);
      solve.typeLetter(puzzle.solution[i]);
      typed++;
    }
    solve.saveElapsed(90);

    // The home screen lists it with a real completion percentage.
    final library = LibraryProvider(pack: pack, progress: progress)..load();
    expect(library.inProgress.length, 1);
    final listing = library.inProgress.first;
    expect(listing.puzzle.id, puzzle.id);
    expect(listing.completion, closeTo(10 / puzzle.fillableCount, 0.001));
    expect(listing.elapsedSeconds, 90);

    // And it no longer shows as unplayed.
    expect(library.library.any((p) => p.id == puzzle.id), isFalse);

    // Resuming restores every letter.
    final resumed = SolveProvider(pack: pack, progress: progress)
      ..open(puzzle.id);
    expect(resumed.entries.length, 10);
    for (final entry in resumed.entries.entries) {
      expect(entry.value, puzzle.solution[entry.key]);
    }

    pack.dispose();
    progress.dispose();
  });
}
