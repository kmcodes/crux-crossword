import 'package:flutter/foundation.dart';

import '../data/pack_database.dart';
import '../data/progress_database.dart';
import '../models/puzzle.dart';

class PuzzleListing {
  const PuzzleListing({
    required this.puzzle,
    required this.completion,
    required this.elapsedSeconds,
    required this.lastPlayed,
    required this.completed,
  });

  final Puzzle puzzle;
  final double completion;
  final int elapsedSeconds;
  final DateTime? lastPlayed;
  final bool completed;
}

class LibraryProvider extends ChangeNotifier {
  LibraryProvider({required PackDatabase pack, required ProgressDatabase progress})
      : _pack = pack,
        _progress = progress;

  final PackDatabase _pack;
  final ProgressDatabase _progress;

  List<PuzzleListing> _inProgress = [];
  List<Puzzle> _library = [];
  int? _difficultyFilter;
  int? _sizeFilter;

  List<PuzzleListing> get inProgress => List.unmodifiable(_inProgress);
  List<Puzzle> get library => List.unmodifiable(_library);
  int? get difficultyFilter => _difficultyFilter;
  int? get sizeFilter => _sizeFilter;

  void load() {
    final all = _pack.allPuzzles();
    final byId = {for (final p in all) p.id: p};
    final summaries = _progress.inProgress();

    _inProgress = [
      for (final s in summaries)
        if (byId.containsKey(s.puzzleId) && !s.completed)
          PuzzleListing(
            puzzle: byId[s.puzzleId]!,
            completion: byId[s.puzzleId]!.fillableCount == 0
                ? 0
                : s.filledCells / byId[s.puzzleId]!.fillableCount,
            elapsedSeconds: s.elapsedSeconds,
            lastPlayed: s.lastPlayed,
            completed: s.completed,
          ),
    ];

    final startedIds = {for (final s in summaries) s.puzzleId};
    _library = all.where((p) {
      if (startedIds.contains(p.id)) return false;
      if (_difficultyFilter != null && p.difficulty != _difficultyFilter) {
        return false;
      }
      if (_sizeFilter != null && p.size != _sizeFilter) return false;
      return true;
    }).toList();

    notifyListeners();
  }

  void setDifficultyFilter(int? value) {
    _difficultyFilter = value;
    load();
  }

  void setSizeFilter(int? value) {
    _sizeFilter = value;
    load();
  }

  Puzzle? randomHard() {
    final hard = _library.where((p) => p.difficulty >= 4).toList();
    if (hard.isEmpty) return _library.isEmpty ? null : _library.first;
    hard.shuffle();
    return hard.first;
  }
}
