import 'package:flutter/material.dart';

import 'router.dart';

class CruxApp extends StatefulWidget {
  const CruxApp({super.key});

  @override
  State<CruxApp> createState() => _CruxAppState();
}

class _CruxAppState extends State<CruxApp> {
  late final _router = buildRouter();

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Crux',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      routerConfig: _router,
    );
  }
}
