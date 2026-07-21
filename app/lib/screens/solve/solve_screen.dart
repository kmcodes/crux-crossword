import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/solve_provider.dart';
import 'widgets/clue_bar.dart';
import 'widgets/grid_view.dart';
import 'widgets/keyboard.dart';

class SolveScreen extends StatefulWidget {
  const SolveScreen({super.key});

  @override
  State<SolveScreen> createState() => _SolveScreenState();
}

class _SolveScreenState extends State<SolveScreen>
    with SingleTickerProviderStateMixin {
  Timer? _timer;
  int _elapsed = 0;
  late final AnimationController _flashController;
  Set<int> _flashing = {};

  /// The justLocked set we most recently started a flash for. Gates the
  /// build-time trigger so a single lock event flashes exactly once, even
  /// after [_flashing] is cleared when the pulse fades. Without this, clearing
  /// [_flashing] on fade-out would make build() re-detect the still-present
  /// justLocked and re-trigger the flash forever.
  Set<int> _lastFlashed = {};

  /// Captured in didChangeDependencies, not read in dispose(). By the time
  /// dispose() runs the element is deactivated and an ancestor lookup throws
  /// "Looking up a deactivated widget's ancestor is unsafe" — which would fire
  /// every time the user leaves a puzzle, the single most common action here.
  SolveProvider? _solve;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _elapsed++;
      if (_elapsed % 10 == 0) {
        _solve?.saveElapsed(_elapsed);
      }
    });
    _flashController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    )
      ..addListener(() {
        if (mounted) setState(() {});
      })
      ..addStatusListener((status) {
        if (!mounted) return;
        // Make the pulse rise then fall (0->1->0). forward() alone ends at 1
        // and holds, which left the last-locked word stuck with a green fill.
        if (status == AnimationStatus.completed) {
          _flashController.reverse();
        } else if (status == AnimationStatus.dismissed) {
          // Fully faded: drop the cells so nothing stays in flashingCells.
          setState(() => _flashing = {});
        }
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _solve = context.read<SolveProvider>();
  }

  @override
  void dispose() {
    _timer?.cancel();
    // Persist the final time when leaving the puzzle.
    _solve?.saveElapsed(_elapsed);
    _flashController.dispose();
    super.dispose();
  }

  void _maybeFlash(Set<int> justLocked) {
    if (justLocked.isEmpty) return;
    _lastFlashed = justLocked;
    _flashing = justLocked;
    // forward(from: 0) sets the value to 0 and animates up without emitting a
    // separate `dismissed` status (which reset() would), so the status
    // listener's dismissed-branch only fires once, at the end of the fade-out.
    _flashController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final solve = context.watch<SolveProvider>();
    final puzzle = solve.puzzle;
    final geometry = solve.geometry;

    if (puzzle == null || geometry == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final justLocked = solve.justLocked;
    if (justLocked.isNotEmpty && !setEquals(justLocked, _lastFlashed)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _maybeFlash(justLocked);
      });
    }

    final percent = (solve.completion * 100).round();

    return Scaffold(
      appBar: AppBar(
        title: Text('Crux  ·  $percent%'),
        actions: [
          IconButton(
            tooltip: solve.pencilMode ? 'Pencil on' : 'Pencil off',
            icon: Icon(solve.pencilMode ? Icons.edit : Icons.edit_outlined),
            onPressed: () => solve.setPencilMode(!solve.pencilMode),
          ),
          IconButton(
            tooltip: solve.assistMode ? 'Assist on' : 'Assist off',
            icon: Icon(solve.assistMode ? Icons.lock : Icons.lock_open_outlined),
            onPressed: () => solve.setAssistMode(!solve.assistMode),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: CrosswordGrid(
                puzzle: puzzle,
                geometry: geometry,
                entries: solve.entries,
                pencilCells: solve.pencilCells,
                selectedCell: solve.selectedCell,
                across: solve.across,
                onCellTapped: solve.selectCell,
                lockedCells: solve.lockedCells,
                flashingCells: _flashing,
                flashValue: _flashController.value,
              ),
            ),
          ),
          ClueBar(
            clue: solve.currentClue,
            onPrevious: solve.previousClue,
            onNext: solve.nextClue,
          ),
          CrosswordKeyboard(
            onLetter: solve.typeLetter,
            onBackspace: solve.backspace,
          ),
        ],
      ),
    );
  }
}
