import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'app/app_controller.dart';
import 'app/app_localizations.dart';
import 'screens/settings_page.dart';

const brandOrange = Color(0xFFF47B20);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = AppController();
  await controller.load();
  runApp(WalkManagerProApp(controller: controller));
}

class WalkManagerProApp extends StatelessWidget {
  const WalkManagerProApp({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => MaterialApp(
        title: 'Walk Manager Pro',
        debugShowCheckedModeBanner: false,
        locale: controller.locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        localeResolutionCallback: (deviceLocale, supported) {
          if (controller.locale != null) return controller.locale;
          if (deviceLocale != null) {
            for (final locale in supported) {
              if (locale.languageCode == deviceLocale.languageCode) return locale;
            }
          }
          return const Locale('en');
        },
        themeMode: controller.themeMode,
        theme: _buildTheme(Brightness.light),
        darkTheme: _buildTheme(Brightness.dark),
        home: HomeShell(controller: controller),
      ),
    );
  }

  ThemeData _buildTheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: brandOrange,
      brightness: brightness,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: dark ? const Color(0xFF121212) : const Color(0xFFF7F7F7),
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? const Color(0xFF1E1E1E) : Colors.white,
        foregroundColor: dark ? Colors.white : const Color(0xFF222222),
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: dark ? const Color(0xFF1E1E1E) : Colors.white,
        elevation: dark ? 0 : 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});
  final AppController controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int index = 0;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final pages = [
      _SimplePage(icon: Icons.dashboard_outlined, title: t.home, description: t.dashboardDescription),
      _SimplePage(icon: Icons.people_outline, title: t.customers, description: t.customersDescription),
      _SimplePage(icon: Icons.calendar_month_outlined, title: t.schedule, description: t.scheduleDescription),
      _SimplePage(icon: Icons.history, title: t.history, description: t.historyDescription),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Walk Manager Pro', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: t.settings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => SettingsPage(controller: widget.controller),
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: pages[index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (value) => setState(() => index = value),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: t.home),
          NavigationDestination(icon: const Icon(Icons.people_outline), label: t.customers),
          NavigationDestination(icon: const Icon(Icons.calendar_month_outlined), label: t.schedule),
          NavigationDestination(icon: const Icon(Icons.history), label: t.history),
        ],
      ),
    );
  }
}

class _SimplePage extends StatelessWidget {
  const _SimplePage({required this.icon, required this.title, required this.description});
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 54, color: brandOrange),
        const SizedBox(height: 14),
        Text(title, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(description, textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]),
    ),
  );
}
