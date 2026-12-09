import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/session_store.dart';
import 'services/settings_store.dart';
import 'services/workspace_service.dart';
import 'theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = SettingsStore();
  await settings.load();
  runApp(
    CodeAgentApp(
      settings: settings,
      sessions: SessionStore(),
      workspace: WorkspaceService(),
    ),
  );
}

class CodeAgentApp extends StatelessWidget {
  final SettingsStore settings;
  final SessionStore sessions;
  final WorkspaceService workspace;

  const CodeAgentApp({
    super.key,
    required this.settings,
    required this.sessions,
    required this.workspace,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final s = settings.s;
        return MaterialApp(
          title: 'CodeAgent',
          debugShowCheckedModeBanner: false,
          themeMode: s.darkMode ? ThemeMode.dark : ThemeMode.light,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          home: s.onboarded
              ? HomeScreen(
                  settings: settings,
                  sessions: sessions,
                  workspace: workspace,
                )
              : OnboardingScreen(settings: settings),
        );
      },
    );
  }
}
