import 'package:flutter/material.dart';

import '../../../models/grid_geometry.dart';
import '../../../models/puzzle.dart';

class CrosswordGrid extends StatelessWidget {
  const CrosswordGrid({
    super.key,
    required this.puzzle,
    required this.geometry,
    required this.entries,
    required this.pencilCells,
    required this.selectedCell,
    required this.across,
    required this.onCellTapped,
    this.lockedCells = const {},
    this.flashingCells = const {},
    this.flashValue = 0.0,
  });

  final Puzzle puzzle;
  final GridGeometry geometry;
  final Map<int, String> entries;
  final Set<int> pencilCells;
  final int selectedCell;
  final bool across;
  final ValueChanged<int> onCellTapped;
  final Set<int> lockedCells;
  final Set<int> flashingCells;
  final double flashValue;

  @override
  Widget build(BuildContext context) {
    final highlighted = geometry
            .clueAt(selectedCell, across: across)
            ?.cells(puzzle.size)
            .toSet() ??
        <int>{};

    return LayoutBuilder(
      builder: (context, constraints) {
        final side = constraints.biggest.shortestSide;
        return InteractiveViewer(
          maxScale: 4,
          child: GestureDetector(
            onTapUp: (details) {
              final cellSize = side / puzzle.size;
              final col = (details.localPosition.dx / cellSize).floor();
              final row = (details.localPosition.dy / cellSize).floor();
              if (row < 0 || col < 0 || row >= puzzle.size || col >= puzzle.size) {
                return;
              }
              onCellTapped(row * puzzle.size + col);
            },
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.square(side),
                painter: _GridPainter(
                  puzzle: puzzle,
                  geometry: geometry,
                  entries: entries,
                  pencilCells: pencilCells,
                  selectedCell: selectedCell,
                  highlighted: highlighted,
                  lockedCells: lockedCells,
                  flashingCells: flashingCells,
                  flashValue: flashValue,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter({
    required this.puzzle,
    required this.geometry,
    required this.entries,
    required this.pencilCells,
    required this.selectedCell,
    required this.highlighted,
    required this.lockedCells,
    required this.flashingCells,
    required this.flashValue,
  });

  final Puzzle puzzle;
  final GridGeometry geometry;
  final Map<int, String> entries;
  final Set<int> pencilCells;
  final int selectedCell;
  final Set<int> highlighted;
  final Set<int> lockedCells;
  final Set<int> flashingCells;
  final double flashValue;

  // Fixed grid palette. A crossword is black-and-white by convention, so the
  // grid renders identically regardless of the phone's light/dark theme —
  // theme-relative colours would invert it (black squares turning light,
  // letters vanishing) when the phone is in dark mode.
  static const _blackSquare = Color(0xFF1A1A1A);
  static const _fillableCell = Color(0xFFFFFFFF);
  static const _selectedCell = Color(0xFFFFDA6B); // warm yellow current cell
  static const _highlightedCell = Color(0xFFA7D8FF); // pale blue current word
  static const _gridLine = Color(0xFF9E9E9E);
  static const _numberColor = Color(0xFF555555);
  static const _inkLetter = Color(0xFF111111);
  static const _pencilLetter = Color(0xFF777777);
  static const _lockedLetter = Color(0xFF2E7D32); // green, matches the flash

  @override
  void paint(Canvas canvas, Size size) {
    final cellSize = size.width / puzzle.size;
    final line = Paint()
      ..color = _gridLine
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    final numbers = _startNumbers();

    for (var index = 0; index < puzzle.grid.length; index++) {
      final row = index ~/ puzzle.size;
      final col = index % puzzle.size;
      final rect = Rect.fromLTWH(
        col * cellSize,
        row * cellSize,
        cellSize,
        cellSize,
      );

      final fill = Paint()..style = PaintingStyle.fill;
      if (puzzle.isBlack(index)) {
        fill.color = _blackSquare;
      } else if (index == selectedCell) {
        fill.color = _selectedCell;
      } else if (highlighted.contains(index)) {
        fill.color = _highlightedCell;
      } else {
        fill.color = _fillableCell;
      }
      canvas.drawRect(rect, fill);
      canvas.drawRect(rect, line);

      if (puzzle.isBlack(index)) continue;

      if (flashingCells.contains(index) && flashValue > 0) {
        // Single green pulse: rise and ease out via flashValue (0->1->0 is
        // driven by the controller in the solve screen). Painted over the base
        // fill so the letter and grid lines still show through faintly.
        final flash = Paint()
          ..style = PaintingStyle.fill
          ..color = Colors.green.withValues(alpha: 0.55 * flashValue);
        canvas.drawRect(rect, flash);
      }

      final number = numbers[index];
      if (number != null) {
        _paintText(
          canvas,
          '$number',
          Offset(rect.left + cellSize * 0.06, rect.top + cellSize * 0.04),
          cellSize * 0.24,
          _numberColor,
        );
      }

      final letter = entries[index];
      if (letter != null && letter.isNotEmpty) {
        final isPencil = pencilCells.contains(index);
        final isLocked = lockedCells.contains(index);
        final color = isLocked
            ? _lockedLetter
            : isPencil
                ? _pencilLetter
                : _inkLetter;
        _paintText(
          canvas,
          letter,
          Offset(rect.left, rect.top + cellSize * 0.22),
          cellSize * 0.58,
          color,
          width: cellSize,
          center: true,
        );
      }
    }
  }

  Map<int, int> _startNumbers() {
    final result = <int, int>{};
    for (final clue in geometry.clues) {
      result[geometry.firstCellOf(clue)] = clue.number;
    }
    return result;
  }

  void _paintText(
    Canvas canvas,
    String text,
    Offset offset,
    double fontSize,
    Color color, {
    double? width,
    bool center = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: center ? TextAlign.center : TextAlign.left,
    )..layout(
        // For centered text, force the layout box to the full cell width so
        // TextAlign.center has room to center the glyph. With minWidth 0 the
        // box shrinks to the glyph and the letter hugs the left edge.
        minWidth: center ? (width ?? 0) : 0,
        maxWidth: width ?? double.infinity,
      );
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.selectedCell != selectedCell ||
      old.highlighted != highlighted ||
      old.flashValue != flashValue ||
      old.flashingCells != flashingCells ||
      old.lockedCells != lockedCells ||
      !identical(old.entries, entries) ||
      old.entries.length != entries.length;
}
