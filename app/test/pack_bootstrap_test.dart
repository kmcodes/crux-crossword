import 'package:crux/data/pack_bootstrap.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('copies when the pack file is missing, regardless of version', () {
    expect(
      shouldCopyPack(bundledVersion: 2, installedVersion: 2, packExists: false),
      isTrue,
    );
  });

  test('copies when the bundled version is newer', () {
    expect(
      shouldCopyPack(bundledVersion: 2, installedVersion: 1, packExists: true),
      isTrue,
    );
  });

  test('does not copy when versions match and the pack exists', () {
    expect(
      shouldCopyPack(bundledVersion: 2, installedVersion: 2, packExists: true),
      isFalse,
    );
  });

  test('does not copy when the installed version is newer', () {
    expect(
      shouldCopyPack(bundledVersion: 2, installedVersion: 3, packExists: true),
      isFalse,
    );
  });
}
