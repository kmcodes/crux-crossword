import 'package:flutter/foundation.dart';

import '../data/pack_database.dart';
import '../data/progress_database.dart';
import '../models/grid_geometry.dart';
import '../models/puzzle.dart';

class SolveProvider extends ChangeNotifier {
  SolveProvider({required PackDatabase pack, required ProgressDatabase progress})
      : _pack = pack,
        _progress = progress;

  final PackDatabase _pack;
  final ProgressDatabase _progress;

  Puzzle? _puzzle;
  GridGeometry? _geometry;
  Map<int, String> _entries = {};
  Set<int> _pencilCells = {};
  int _selectedCell = 0;
  bool _across = true;
  bool _pencilMode = false;
  Set<int> _lockedCells = {};
  Set<int> _justLocked = {};
  bool _assistMode = false;

  Puzzle? get puzzle => _puzzle;
  GridGeometry? get geometry => _geometry;
  Map<int, String> get entries => Map.unmodifiable(_entries);
  Set<int> get pencilCells => Set.unmodifiable(_pencilCells);
  int get selectedCell => _selectedCell;
  bool get across => _across;
  bool get pencilMode => _pencilMode;
  Set<int> get lockedCells => Set.unmodifiable(_lockedCells);
  Set<int> get justLocked => Set.unmodifiable(_justLocked);
  bool get assistMode => _assistMode;

  void setAssistMode(bool value) {
    final puzzle = _puzzle;
    _assistMode = value;
    if (puzzle != null) _progress.setAssist(puzzle.id, value);
    notifyListeners();
  }

  Clue? get currentClue => _geometry?.clueAt(_selectedCell, across: _across);

  double get completion => _geometry?.completion(_entries) ?? 0;

  bool get solved => _geometry?.isCorrect(_entries) ?? false;

  void open(int puzzleId) {
    final puzzle = _pack.puzzleById(puzzleId);
    _puzzle = puzzle;
    _geometry = GridGeometry(puzzle, _pack.cluesFor(puzzleId));
    _entries = _progress.entriesFor(puzzleId);
    _pencilCells = _progress.pencilCellsFor(puzzleId);
    _lockedCells = _progress.lockedCellsFor(puzzleId);
    _justLocked = {};
    _assistMode = _progress.assistFor(puzzleId);
    _across = true;
    _selectedCell = _firstFillableCell(puzzle);
    notifyListeners();
  }

  void selectCell(int cellIndex) {
    final puzzle = _puzzle;
    if (puzzle == null || puzzle.isBlack(cellIndex)) return;
    if (cellIndex == _selectedCell) {
      _across = !_across;
    } else {
      _selectedCell = cellIndex;
    }
    notifyListeners();
  }

  void toggleDirection() {
    _across = !_across;
    notifyListeners();
  }

  void setPencilMode(bool value) {
    _pencilMode = value;
    notifyListeners();
  }

  void typeLetter(String letter) {
    final puzzle = _puzzle;
    final geometry = _geometry;
    if (puzzle == null || geometry == null) return;
    if (puzzle.isBlack(_selectedCell)) return;

    _justLocked = {};

    // Locked cells are read-only, but the cursor still advances through them.
    if (_lockedCells.contains(_selectedCell)) {
      final next = geometry.nextCell(_selectedCell, across: _across);
      if (next != null) _selectedCell = next;
      notifyListeners();
      return;
    }

    final upper = letter.toUpperCase();
    _entries[_selectedCell] = upper;
    if (_pencilMode) {
      _pencilCells.add(_selectedCell);
    } else {
      _pencilCells.remove(_selectedCell);
    }

    // Autosave on every keystroke: leaving mid-solve must never lose state.
    _progress.setLetter(puzzle.id, _selectedCell, upper, pencil: _pencilMode);

    final filledCell = _selectedCell;
    final next = geometry.nextCell(_selectedCell, across: _across);
    if (next != null) _selectedCell = next;

    if (_assistMode) {
      _justLocked = _lockCompletedWordsAt(filledCell);
    }

    if (geometry.isCorrect(_entries)) {
      _progress.markCompleted(puzzle.id);
    }
    notifyListeners();
  }

  void backspace() {
    final puzzle = _puzzle;
    final geometry = _geometry;
    if (puzzle == null || geometry == null) return;

    if (_entries.containsKey(_selectedCell)) {
      if (_lockedCells.contains(_selectedCell)) {
        notifyListeners();
        return;
      }
      _entries.remove(_selectedCell);
      _pencilCells.remove(_selectedCell);
      _progress.clearLetter(puzzle.id, _selectedCell);
    } else {
      final previous = geometry.previousCell(_selectedCell, across: _across);
      if (previous != null) {
        _selectedCell = previous;
        if (_lockedCells.contains(previous)) {
          notifyListeners();
          return;
        }
        _entries.remove(previous);
        _pencilCells.remove(previous);
        _progress.clearLetter(puzzle.id, previous);
      }
    }
    notifyListeners();
  }

  void nextClue() => _jumpClue(forward: true);

  void previousClue() => _jumpClue(forward: false);

  void saveElapsed(int seconds) {
    final puzzle = _puzzle;
    if (puzzle == null) return;
    _progress.saveElapsed(puzzle.id, seconds);
  }

  void _jumpClue({required bool forward}) {
    final geometry = _geometry;
    final current = currentClue;
    if (geometry == null || current == null) return;
    final target =
        forward ? geometry.nextClue(current) : geometry.previousClue(current);
    if (target == null) return;
    _selectedCell = geometry.firstCellOf(target);
    notifyListeners();
  }

  /// When assist is on, any across/down word through [cellIndex] that is now
  /// complete and equals its answer gets locked. Returns the cells newly
  /// locked so the UI can flash them. A cell's solution letter is the same
  /// across and down, so locking a correct word can never trap a needed fix.
  Set<int> _lockCompletedWordsAt(int cellIndex) {
    final puzzle = _puzzle;
    final geometry = _geometry;
    if (puzzle == null || geometry == null) return {};
    final newly = <int>{};
    for (final across in [true, false]) {
      final clue = geometry.clueAt(cellIndex, across: across);
      if (clue == null) continue;
      final cells = clue.cells(puzzle.size);
      final buffer = StringBuffer();
      var complete = true;
      for (final cell in cells) {
        final letter = _entries[cell];
        if (letter == null || letter.isEmpty) {
          complete = false;
          break;
        }
        buffer.write(letter);
      }
      if (complete && buffer.toString() == clue.answer) {
        for (final cell in cells) {
          if (_lockedCells.add(cell)) newly.add(cell);
        }
      }
    }
    if (newly.isNotEmpty) _progress.lockCells(puzzle.id, newly);
    return newly;
  }

  int _firstFillableCell(Puzzle puzzle) {
    for (var i = 0; i < puzzle.grid.length; i++) {
      if (!puzzle.isBlack(i)) return i;
    }
    return 0;
  }
}
