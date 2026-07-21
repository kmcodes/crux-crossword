import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../providers/library_provider.dart';
import 'widgets/puzzle_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.appVersion});

  final String appVersion;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    // Never load data inside build().
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<LibraryProvider>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Crux'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'In Progress'),
              Tab(text: 'Library'),
            ],
          ),
        ),
        drawer: Drawer(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              const DrawerHeader(
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Text('Crux', style: TextStyle(fontSize: 28)),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text('Version ${widget.appVersion}'),
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _InProgressTab(library: library),
            _LibraryTab(library: library),
          ],
        ),
      ),
    );
  }
}

class _InProgressTab extends StatelessWidget {
  const _InProgressTab({required this.library});

  final LibraryProvider library;

  @override
  Widget build(BuildContext context) {
    final listings = library.inProgress;
    if (listings.isEmpty) {
      return const Center(child: Text('Nothing in progress'));
    }
    return ListView.builder(
      itemCount: listings.length,
      itemBuilder: (context, index) {
        final listing = listings[index];
        return PuzzleCard(
          puzzle: listing.puzzle,
          completion: listing.completion,
          elapsedSeconds: listing.elapsedSeconds,
          onTap: () => context
              .push('/solve/${listing.puzzle.id}')
              .then((_) => library.load()),
        );
      },
    );
  }
}

class _LibraryTab extends StatelessWidget {
  const _LibraryTab({required this.library});

  final LibraryProvider library;

  @override
  Widget build(BuildContext context) {
    final puzzles = library.library;
    if (puzzles.isEmpty) {
      return const Center(child: Text('No puzzles in the pack'));
    }
    return ListView.builder(
      itemCount: puzzles.length,
      itemBuilder: (context, index) {
        final puzzle = puzzles[index];
        return PuzzleCard(
          puzzle: puzzle,
          onTap: () => context
              .push('/solve/${puzzle.id}')
              .then((_) => library.load()),
        );
      },
    );
  }
}
