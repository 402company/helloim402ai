import 'package:flutter/material.dart';

import '../services/session_store.dart';
import '../services/settings_store.dart';
import '../services/workspace_service.dart';
import 'language_screen.dart';
import 'chat_screen.dart';
import 'creator_screen.dart';
import 'sessions_screen.dart';
import 'settings_screen.dart';
import 'workspace_screen.dart';

/// Layar utama dengan navigasi bawah: Chat, Kreator, Workspace, Riwayat, Pengaturan.
class HomeScreen extends StatefulWidget {
  final SettingsStore settings;
  final SessionStore sessions;
  final WorkspaceService workspace;

  const HomeScreen({
    super.key,
    required this.settings,
    required this.sessions,
    required this.workspace,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          ChatScreen(
            settings: widget.settings,
            sessions: widget.sessions,
            workspace: widget.workspace,
          ),
          CreatorScreen(workspace: widget.workspace, settings: widget.settings),
          LanguageScreen(
            settings: widget.settings,
            workspace: widget.workspace,
          ),
          WorkspaceScreen(workspace: widget.workspace),
          SessionsScreen(
            sessions: widget.sessions,
            workspace: widget.workspace,
            onOpen: () => setState(() => _index = 0),
          ),
          SettingsScreen(settings: widget.settings, sessions: widget.sessions),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline_rounded),
            selectedIcon: Icon(Icons.chat_bubble_rounded),
            label: 'Chat',
          ),
          NavigationDestination(
            icon: Icon(Icons.movie_outlined),
            selectedIcon: Icon(Icons.movie_rounded),
            label: '402XXX',
          ),
          NavigationDestination(
            icon: Icon(Icons.record_voice_over_outlined),
            selectedIcon: Icon(Icons.record_voice_over_rounded),
            label: 'Belajar',
          ),
          NavigationDestination(
            icon: Icon(Icons.folder_outlined),
            selectedIcon: Icon(Icons.folder_rounded),
            label: 'Workspace',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_rounded),
            label: 'Riwayat',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Pengaturan',
          ),
        ],
      ),
    );
  }
}
