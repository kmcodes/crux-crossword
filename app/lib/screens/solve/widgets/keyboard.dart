import 'package:flutter/material.dart';

/// In-app keyboard. The system keyboard is deliberately not used: it brings
/// autocorrect, suggestions, and layout shifts that fight a crossword grid.
class CrosswordKeyboard extends StatelessWidget {
  const CrosswordKeyboard({
    super.key,
    required this.onLetter,
    required this.onBackspace,
  });

  final ValueChanged<String> onLetter;
  final VoidCallback onBackspace;

  static const _rows = <String>[
    'QWERTYUIOP',
    'ASDFGHJKL',
    'ZXCVBNM',
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < _rows.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final letter in _rows[i].split(''))
                      _Key(label: letter, onTap: () => onLetter(letter)),
                    if (i == _rows.length - 1)
                      _Key(label: '⌫', onTap: onBackspace, wide: true),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.label, required this.onTap, this.wide = false});

  final String label;
  final VoidCallback onTap;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: wide ? 2 : 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(6),
            child: Container(
              height: 46,
              alignment: Alignment.center,
              child: Text(label,
                  style: Theme.of(context).textTheme.titleMedium),
            ),
          ),
        ),
      ),
    );
  }
}
