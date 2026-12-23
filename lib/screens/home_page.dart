import 'package:flutter/material.dart';
import '../../utils/constants.dart';
import 'account_pages.dart';
import 'outfit_pages.dart';
import 'profile_tab.dart';
import 'utility_pages.dart';
import 'wardrobe_pages.dart';
import '../widgets/app_drawer.dart';

class HomePage extends StatefulWidget {
  final String? initialImagePath;
  final bool navigateToAddItem;

  const HomePage({
    super.key,
    this.initialImagePath,
    this.navigateToAddItem = false,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _currentIndex = 0;

  final List<Widget> _pages = [
    const ProfileTab(),
    const BrowsePage(),
    const GalleryPage(),
    const SettingsPage(),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.navigateToAddItem) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showAddItemOptions(context);
      });
    }
  }

  Future<void> _openCreate() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CreateOutfitPage()),
    );
    if (result == true) wardrobeRefresh.value++;
  }

  @override
  Widget build(BuildContext context) {
    if (_pages.isEmpty) {
      return Scaffold(
        backgroundColor: linen,
        body: Center(child: CircularProgressIndicator(color: forestInk)),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      drawer: const AppDrawer(),
      // IndexedStack keeps each tab alive (no reload when switching tabs)
      body: IndexedStack(index: _currentIndex, children: _pages),
      floatingActionButton: FloatingActionButton(
        onPressed: () => showAddItemOptions(context),
        backgroundColor: forestInk,
        child: const Icon(Icons.add_rounded, color: Colors.white),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: null,
    );
  }
}
