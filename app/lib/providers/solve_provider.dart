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

  Puzzle? get puzzle => _puzzle;
  GridGeometry? get geometry => _geometry;
  Map<int, String> get entries => Map.unmodifiable(_entries);
  Set<int> get pencilCells => Set.unmodifiable(_pencilCells);
  int get selectedCell => _selectedCell;
  bool get across => _across;
  bool get pencilMode => _pencilMode;

  Clue? get currentClue => _geometry?.clueAt(_selectedCell, across: _across);

  double get completion => _geometry?.completion(_entries) ?? 0;

  bool get solved => _geometry?.isCorrect(_entries) ?? false;

  void open(int puzzleId) {
    final puzzle = _pack.puzzleById(puzzleId);
    _puzzle = puzzle;
    _geometry = GridGeometry(puzzle, _pack.cluesFor(puzzleId));
    _entries = _progress.entriesFor(puzzleId);
    _pencilCells = _progress.pencilCellsFor(puzzleId);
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

    final upper = letter.toUpperCase();
    _entries[_selectedCell] = upper;
    if (_pencilMode) {
      _pencilCells.add(_selectedCell);
    } else {
      _pencilCells.remove(_selectedCell);
    }

    // Autosave on every keystroke: leaving mid-solve must never lose state.
    _progress.setLetter(puzzle.id, _selectedCell, upper, pencil: _pencilMode);

    final next = geometry.nextCell(_selectedCell, across: _across);
    if (next != null) _selectedCell = next;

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
      _entries.remove(_selectedCell);
      _pencilCells.remove(_selectedCell);
      _progress.clearLetter(puzzle.id, _selectedCell);
    } else {
      final previous = geometry.previousCell(_selectedCell, across: _across);
      if (previous != null) {
        _selectedCell = previous;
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

  int _firstFillableCell(Puzzle puzzle) {
    for (var i = 0; i < puzzle.grid.length; i++) {
      if (!puzzle.isBlack(i)) return i;
    }
    return 0;
  }
}
