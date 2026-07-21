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
  });

  final Puzzle puzzle;
  final GridGeometry geometry;
  final Map<int, String> entries;
  final Set<int> pencilCells;
  final int selectedCell;
  final bool across;
  final ValueChanged<int> onCellTapped;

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
                  theme: Theme.of(context),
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
    required this.theme,
  });

  final Puzzle puzzle;
  final GridGeometry geometry;
  final Map<int, String> entries;
  final Set<int> pencilCells;
  final int selectedCell;
  final Set<int> highlighted;
  final ThemeData theme;

  @override
  void paint(Canvas canvas, Size size) {
    final cellSize = size.width / puzzle.size;
    final line = Paint()
      ..color = theme.colorScheme.outline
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
        fill.color = theme.colorScheme.onSurface;
      } else if (index == selectedCell) {
        fill.color = theme.colorScheme.primaryContainer;
      } else if (highlighted.contains(index)) {
        fill.color = theme.colorScheme.secondaryContainer;
      } else {
        fill.color = theme.colorScheme.surface;
      }
      canvas.drawRect(rect, fill);
      canvas.drawRect(rect, line);

      if (puzzle.isBlack(index)) continue;

      final number = numbers[index];
      if (number != null) {
        _paintText(
          canvas,
          '$number',
          Offset(rect.left + cellSize * 0.06, rect.top + cellSize * 0.04),
          cellSize * 0.24,
          theme.colorScheme.onSurfaceVariant,
        );
      }

      final letter = entries[index];
      if (letter != null && letter.isNotEmpty) {
        final isPencil = pencilCells.contains(index);
        _paintText(
          canvas,
          letter,
          Offset(rect.left, rect.top + cellSize * 0.22),
          cellSize * 0.58,
          isPencil
              ? theme.colorScheme.onSurfaceVariant
              : theme.colorScheme.onSurface,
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
    )..layout(minWidth: 0, maxWidth: width ?? double.infinity);
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.selectedCell != selectedCell ||
      old.highlighted != highlighted ||
      !identical(old.entries, entries) ||
      old.entries.length != entries.length;
}
