import 'package:flutter/material.dart';

import '../../../models/puzzle.dart';

class PuzzleCard extends StatelessWidget {
  const PuzzleCard({
    super.key,
    required this.puzzle,
    required this.onTap,
    this.completion,
    this.elapsedSeconds,
  });

  final Puzzle puzzle;
  final VoidCallback onTap;

  /// Null in the Library tab, where nothing has been started yet.
  final double? completion;
  final int? elapsedSeconds;

  String get _elapsedLabel {
    final seconds = elapsedSeconds ?? 0;
    final minutes = seconds ~/ 60;
    return minutes < 60
        ? '${minutes}m'
        : '${minutes ~/ 60}h ${minutes % 60}m';
  }

  @override
  Widget build(BuildContext context) {
    final percent = completion == null ? null : (completion! * 100).round();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        onTap: onTap,
        title: Text('${puzzle.size}×${puzzle.size}  ·  '
            'Difficulty ${puzzle.difficulty}'),
        subtitle: percent == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LinearProgressIndicator(value: completion),
                    const SizedBox(height: 4),
                    Text('$percent% complete  ·  $_elapsedLabel'),
                  ],
                ),
              ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}
