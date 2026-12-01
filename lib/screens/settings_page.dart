import 'package:flutter/material.dart';
import '../app/app_controller.dart';
import '../app/app_localizations.dart';
import '../services/walk_notification_service.dart';
import '../services/auth_service.dart';
import 'login_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.controller, this.onLogout});
  final AppController controller;
  final VoidCallback? onLogout;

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
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.notifications_active_outlined),
                  title: Text(t.locale.languageCode == 'hi' ? 'वॉक अलर्ट' : 'Walk alerts'),
                  subtitle: Text(t.locale.languageCode == 'hi' ? 'वॉक से 30 मिनट पहले और शुरू न होने पर 1 मिनट बाद अलर्ट। सही समय के लिए Notifications और Alarms & reminders की अनुमति दें।' : '30-minute reminder and 1-minute missed-start alert. Allow Notifications and Alarms & reminders for precise timing.'),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () async {
                      try {
                        await WalkNotificationService.instance.requestPermissions();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(t.locale.languageCode == 'hi' ? 'अनुमति का अनुरोध किया गया। अलर्ट बंद हों तो Android Settings में अनुमति जाँचें।' : 'Permission request completed. Check Android Settings if alerts remain disabled.')),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Could not open notification permissions: $e')),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.notifications_active),
                    label: Text(t.locale.languageCode == 'hi' ? 'नोटिफिकेशन अलर्ट चालू करें' : 'Enable notification alerts'),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.lock_outline, color: Color(0xFFF47B20)),
              title: Text(t.locale.languageCode == 'hi' ? 'Cloud अकाउंट Login' : 'Cloud account login'),
              subtitle: Text(AuthService.instance.isConfigured
                  ? (t.locale.languageCode == 'hi' ? 'सुरक्षित सर्वर Login' : 'Secure server sign-in')
                  : (t.locale.languageCode == 'hi' ? 'सर्वर Deploy होने के बाद उपलब्ध होगा' : 'Available after the secure server is deployed')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const LoginPage())),
            ),
          ),
          if (onLogout != null && AuthService.instance.isConfigured)
            Card(
              child: ListTile(
                leading: const Icon(Icons.logout, color: Colors.red),
                title: Text(t.locale.languageCode == 'hi' ? 'Cloud अकाउंट से Logout' : 'Sign out of cloud account'),
                subtitle: Text(t.locale.languageCode == 'hi' ? 'इस डिवाइस का Session बंद करें' : 'Revoke this device session'),
                onTap: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: Text(t.locale.languageCode == 'hi' ? 'Logout करें?' : 'Sign out?'),
                      content: Text(t.locale.languageCode == 'hi' ? 'इस डिवाइस का Cloud Session बंद हो जाएगा।' : 'This device cloud session will be revoked.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(t.locale.languageCode == 'hi' ? 'रद्द करें' : 'Cancel')),
                        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(t.locale.languageCode == 'hi' ? 'Logout' : 'Sign out')),
                      ],
                    ),
                  );
                  if (confirm == true) await onLogout!();
                },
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
      ListTile(
        leading: Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off,
            color: selected ? Theme.of(context).colorScheme.primary : null),
        title: Text(title),
        dense: true,
        contentPadding: EdgeInsets.zero,
        onTap: onTap,
      );
}
