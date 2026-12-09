import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/notification_service.dart';
import 'services/session_store.dart';
import 'services/settings_store.dart';
import 'services/workspace_service.dart';
import 'theme.dart';

class _LifecycleObserver with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    NotificationService.instance.appInForeground =
        state == AppLifecycleState.resumed;
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  WidgetsBinding.instance.addObserver(_LifecycleObserver());
  final settings = SettingsStore();
  await settings.load();
  await NotificationService.instance.init();
  runApp(
    Company402App(
      settings: settings,
      sessions: SessionStore(),
      workspace: WorkspaceService(),
    ),
  );
}

class Company402App extends StatelessWidget {
  final SettingsStore settings;
  final SessionStore sessions;
  final WorkspaceService workspace;

  const Company402App({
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
          title: '402Company',
          debugShowCheckedModeBanner: false,
          themeMode: s.darkMode ? ThemeMode.dark : ThemeMode.light,
          theme: AppTheme.light(seedColor: Color(s.themeSeed)),
          darkTheme: AppTheme.dark(
            seedColor: Color(s.themeSeed),
            amoled: s.amoled,
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(s.chatFontScale.clamp(0.8, 1.5)),
            ),
            child: child ?? const SizedBox.shrink(),
          ),
          home: s.onboarded
              ? LockGate(
                  settings: settings,
                  child: HomeScreen(
                    settings: settings,
                    sessions: sessions,
                    workspace: workspace,
                  ),
                )
              : OnboardingScreen(settings: settings),
        );
      },
    );
  }
}

/// Gerbang PIN: kalau user mengaktifkan kunci app, minta PIN dulu.
class LockGate extends StatefulWidget {
  final SettingsStore settings;
  final Widget child;

  const LockGate({super.key, required this.settings, required this.child});

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> {
  final _pinCtrl = TextEditingController();
  bool _unlocked = false;

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  void _tryUnlock() {
    if (_pinCtrl.text.trim() == widget.settings.s.appPin) {
      setState(() => _unlocked = true);
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('PIN salah')));
      _pinCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pin = widget.settings.s.appPin;
    if (pin.isEmpty || _unlocked) return widget.child;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.lock_rounded,
                  size: 34,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                '402Company terkunci',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'Masukkan PIN untuk membuka.',
                style: TextStyle(color: scheme.outline),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(
                  hintText: 'PIN',
                  prefixIcon: Icon(Icons.pin_rounded),
                ),
                onSubmitted: (_) => _tryUnlock(),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _tryUnlock,
                icon: const Icon(Icons.lock_open_rounded),
                label: const Text('Buka'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
