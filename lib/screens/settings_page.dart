import 'package:flutter/material.dart';
import '../app/app_controller.dart';
import '../app/app_localizations.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.settings)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(t.preferences, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.language), title: Text(t.language), subtitle: Text(t.languageHelp)),
                _choice(context, t.followPhone, controller.locale == null, () => controller.setLanguage(null)),
                _choice(context, t.hindi, controller.locale?.languageCode == 'hi', () => controller.setLanguage('hi')),
                _choice(context, t.english, controller.locale?.languageCode == 'en', () => controller.setLanguage('en')),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.palette_outlined), title: Text(t.appearance), subtitle: Text(t.appearanceHelp)),
                _choice(context, t.system, controller.themeMode == ThemeMode.system, () => controller.setTheme(ThemeMode.system)),
                _choice(context, t.light, controller.themeMode == ThemeMode.light, () => controller.setTheme(ThemeMode.light)),
                _choice(context, t.dark, controller.themeMode == ThemeMode.dark, () => controller.setTheme(ThemeMode.dark)),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _choice(BuildContext context, String title, bool selected, VoidCallback onTap) =>
      RadioListTile<bool>(
        value: true,
        groupValue: selected,
        onChanged: (_) => onTap(),
        title: Text(title),
        dense: true,
        contentPadding: EdgeInsets.zero,
      );
}
