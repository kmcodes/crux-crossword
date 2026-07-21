import 'package:flutter/material.dart';

import '../../../models/puzzle.dart';

class ClueBar extends StatelessWidget {
  const ClueBar({
    super.key,
    required this.clue,
    required this.onPrevious,
    required this.onNext,
  });

  final Clue? clue;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final current = clue;
    return Container(
      color: Theme.of(context).colorScheme.secondaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Row(
        children: [
          IconButton(
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left),
            tooltip: 'Previous clue',
          ),
          Expanded(
            child: Text(
              current == null
                  ? ''
                  : '${current.number}${current.isAcross ? 'A' : 'D'}  '
                      '${current.text}',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
          IconButton(
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right),
            tooltip: 'Next clue',
          ),
        ],
      ),
    );
  }
}
