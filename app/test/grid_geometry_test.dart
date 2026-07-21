import 'package:crux/models/grid_geometry.dart';
import 'package:crux/models/puzzle.dart';
import 'package:flutter_test/flutter_test.dart';

// 3x3, no black squares. Rows TEN/ARE/RAT, columns TAR/ERA/NET.
const puzzle = Puzzle(
  id: 1,
  size: 3,
  difficulty: 3,
  grid: '.........',
  solution: 'TENARERAT',
);

const clues = [
  Clue(direction: 'A', number: 1, row: 0, col: 0, length: 3,
      text: 'Count', answer: 'TEN'),
  Clue(direction: 'A', number: 4, row: 1, col: 0, length: 3,
      text: 'Exist', answer: 'ARE'),
  Clue(direction: 'A', number: 5, row: 2, col: 0, length: 3,
      text: 'Rodent', answer: 'RAT'),
  Clue(direction: 'D', number: 1, row: 0, col: 0, length: 3,
      text: 'Pitch', answer: 'TAR'),
  Clue(direction: 'D', number: 2, row: 0, col: 1, length: 3,
      text: 'Age', answer: 'ERA'),
  Clue(direction: 'D', number: 3, row: 0, col: 2, length: 3,
      text: 'Court divider', answer: 'NET'),
];

void main() {
  final geometry = GridGeometry(puzzle, clues);

  test('finds the across and down clue covering a cell', () {
    expect(geometry.clueAt(4, across: true)?.number, 4);
    expect(geometry.clueAt(4, across: false)?.number, 2);
  });

  test('advances within a word and stops at the end', () {
    expect(geometry.nextCell(0, across: true), 1);
    expect(geometry.nextCell(1, across: true), 2);
    expect(geometry.nextCell(2, across: true), isNull);
  });

  test('advances downward by a full row', () {
    expect(geometry.nextCell(0, across: false), 3);
    expect(geometry.nextCell(6, across: false), isNull);
  });

  test('moves backward within a word', () {
    expect(geometry.previousCell(1, across: true), 0);
    expect(geometry.previousCell(0, across: true), isNull);
  });

  test('cycles through clues in order', () {
    final first = clues[0];
    expect(geometry.nextClue(first)?.number, 4);
    expect(geometry.previousClue(clues[1])?.number, 1);
  });

  test('completion counts filled fillable cells', () {
    expect(geometry.completion({}), 0.0);
    expect(geometry.completion({0: 'T', 1: 'E', 2: 'N'}), closeTo(3 / 9, 0.001));
    final full = {for (var i = 0; i < 9; i++) i: puzzle.solution[i]};
    expect(geometry.completion(full), 1.0);
  });

  test('isCorrect only when every cell matches the solution', () {
    final full = {for (var i = 0; i < 9; i++) i: puzzle.solution[i]};
    expect(geometry.isCorrect(full), isTrue);

    final wrong = Map<int, String>.from(full)..[0] = 'X';
    expect(geometry.isCorrect(wrong), isFalse);
    expect(geometry.isCorrect({0: 'T'}), isFalse);
  });
}
