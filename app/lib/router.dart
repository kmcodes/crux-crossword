import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'providers/solve_provider.dart';
import 'screens/home/home_screen.dart';
import 'screens/solve/solve_screen.dart';

GoRouter buildRouter(String appVersion) => GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => HomeScreen(appVersion: appVersion),
          routes: [
            GoRoute(
              path: 'solve/:id',
              builder: (context, state) {
                final id = int.parse(state.pathParameters['id']!);
                context.read<SolveProvider>().open(id);
                return const SolveScreen();
              },
            ),
          ],
        ),
      ],
    );
