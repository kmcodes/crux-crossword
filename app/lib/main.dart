import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/pack_bootstrap.dart';
import 'data/pack_database.dart';
import 'data/progress_database.dart';
import 'providers/library_provider.dart';
import 'providers/solve_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final documents = await getApplicationDocumentsDirectory();
  final packPath = p.join(documents.path, 'puzzles.sqlite');

  final progress =
      ProgressDatabase.openAt(p.join(documents.path, 'progress.sqlite'));

  // Copy the bundled pack out (sqlite3 cannot read the asset bundle directly)
  // on first install or whenever a newer pack ships. Progress lives in its own
  // file and is never overwritten by this.
  final bundledVersion = await _bundledPackVersion();
  final packFile = File(packPath);
  if (shouldCopyPack(
    bundledVersion: bundledVersion,
    installedVersion: progress.installedPackVersion(),
    packExists: packFile.existsSync(),
  )) {
    final bytes = await rootBundle.load('assets/puzzles.sqlite');
    await packFile.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
    progress.setInstalledPackVersion(bundledVersion);
  }

  final pack = PackDatabase.open(packPath);

  final info = await PackageInfo.fromPlatform();
  final appVersion = info.version;

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => LibraryProvider(pack: pack, progress: progress),
        ),
        ChangeNotifierProvider(
          create: (_) => SolveProvider(pack: pack, progress: progress),
        ),
      ],
      child: CruxApp(appVersion: appVersion),
    ),
  );
}

/// Reads the bundled pack version integer. On any read/parse failure, falls
/// back to 1 so a malformed asset behaves like the original copy-once logic.
Future<int> _bundledPackVersion() async {
  try {
    final text = await rootBundle.loadString('assets/pack_version.txt');
    return int.parse(text.trim());
  } catch (_) {
    return 1;
  }
}
