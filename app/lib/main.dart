import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/pack_database.dart';
import 'data/progress_database.dart';
import 'providers/library_provider.dart';
import 'providers/solve_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final documents = await getApplicationDocumentsDirectory();
  final packPath = p.join(documents.path, 'puzzles.sqlite');

  // sqlite3 cannot read from the asset bundle directly, so the bundled pack is
  // copied out once. Progress lives in its own file and is never overwritten.
  final packFile = File(packPath);
  if (!packFile.existsSync()) {
    final bytes = await rootBundle.load('assets/puzzles.sqlite');
    await packFile.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
  }

  final pack = PackDatabase.open(packPath);
  final progress =
      ProgressDatabase.openAt(p.join(documents.path, 'progress.sqlite'));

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
      child: const CruxApp(),
    ),
  );
}
