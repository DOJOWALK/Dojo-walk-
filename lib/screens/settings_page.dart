import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../app/app_controller.dart';
import '../data/app_data.dart';
import '../app/app_localizations.dart';
import '../services/walk_notification_service.dart';
import '../services/auth_service.dart';
import '../services/cloud_sync_service.dart';
import 'login_page.dart';
import 'backup_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.controller, required this.data, this.onLogout});
  final AppController controller;
  final AppData data;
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
          const OwnerProfileCard(),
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
          if (AuthService.instance.isConfigured)
            Card(
              child: ListTile(
                leading: const Icon(Icons.cloud_sync_outlined, color: Color(0xFFF47B20)),
                title: Text(t.locale.languageCode == 'hi' ? 'Cloud पर डेटा Sync करें' : 'Sync data to cloud'),
                subtitle: Text(t.locale.languageCode == 'hi' ? 'ग्राहक, वॉक, GPS रूट, पेमेंट और खर्च सुरक्षित सर्वर पर भेजें' : 'Send customers, walks, GPS routes, payments and expenses to the secure server'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _syncNow(context, t.locale.languageCode == 'hi'),
              ),
            ),
          if (AuthService.instance.isConfigured)
            Card(
              child: ListTile(
                leading: const Icon(Icons.cloud_download_outlined, color: Color(0xFFF47B20)),
                title: Text(t.locale.languageCode == 'hi' ? 'Cloud से डेटा Restore करें' : 'Restore data from cloud'),
                subtitle: Text(t.locale.languageCode == 'hi' ? 'Cloud के नए रिकॉर्ड फोन में जोड़ें। पुराने फोन के रिकॉर्ड सुरक्षित रहेंगे।' : 'Merge cloud records into this phone. Existing local records are kept.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _restoreCloudNow(context, t.locale.languageCode == 'hi'),
              ),
            ),
          if (AuthService.instance.isConfigured)
            Card(
              child: ListTile(
                leading: const Icon(Icons.cloud_done_outlined, color: Color(0xFFF47B20)),
                title: Text(t.locale.languageCode == 'hi' ? 'Cloud डेटा स्थिति' : 'Cloud data status'),
                subtitle: Text(t.locale.languageCode == 'hi' ? 'सर्वर पर मौजूद रिकॉर्ड और आखिरी सफल Sync देखें' : 'View server record counts and last completed sync'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showCloudStatus(context, t.locale.languageCode == 'hi'),
              ),
            ),
          if (AuthService.instance.isConfigured)
            Card(
              child: ListTile(
                leading: const Icon(Icons.devices_other, color: Color(0xFFF47B20)),
                title: Text(t.locale.languageCode == 'hi' ? 'डिवाइस सुरक्षा' : 'Device security'),
                subtitle: Text(t.locale.languageCode == 'hi' ? 'Login किए हुए डिवाइस देखें और पुराने डिवाइस हटाएँ' : 'View signed-in devices and revoke old devices'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showDevices(context, t.locale.languageCode == 'hi'),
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
          Text(t.locale.languageCode == 'hi' ? 'डेटा और बैकअप' : 'Data & Backup',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.cloud_upload_outlined, color: Color(0xFFF47B20)),
              title: Text(t.locale.languageCode == 'hi' ? 'बैकअप और Restore' : 'Backup & Restore'),
              subtitle: Text(t.locale.languageCode == 'hi' ? 'डेटा का बैकअप बनाएँ या वापस Restore करें' : 'Create a data backup or restore your data'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => BackupPage(data: data))),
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



  Future<void> _syncNow(BuildContext context, bool hindi) async {
    final dialog = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(children: [
          const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(width: 16),
          Expanded(child: Text(hindi ? 'डेटा Cloud पर भेजा जा रहा है…' : 'Syncing data to cloud…')),
        ]),
      ),
    );
    try {
      final result = await CloudSyncService.instance.syncAll(data);
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
      await dialog;
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(hindi
          ? 'Sync पूरा: ${result.customers} ग्राहक, ${result.walks} वॉक, ${result.routePoints} GPS पॉइंट, ${result.payments} पेमेंट, ${result.expenses} खर्च।'
          : 'Sync complete: ${result.customers} customers, ${result.walks} walks, ${result.routePoints} GPS points, ${result.payments} payments, ${result.expenses} expenses.'),
        duration: const Duration(seconds: 6),
      ));
    } catch (error) {
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
      await dialog;
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${hindi ? 'Cloud Sync असफल' : 'Cloud sync failed'}: $error'),
        duration: const Duration(seconds: 6),
      ));
    }
  }


  Future<void> _restoreCloudNow(BuildContext context, bool hindi) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(hindi ? 'Cloud से Merge Restore?' : 'Merge restore from cloud?'),
        content: Text(hindi
          ? 'Cloud के नए रिकॉर्ड इस फोन में जुड़ेंगे। पहले से मौजूद फोन के रिकॉर्ड नहीं मिटेंगे। एक ही ID वाले रिकॉर्ड में फोन वाला रिकॉर्ड रखा जाएगा।'
          : 'New cloud records will be added to this phone. Existing phone records will not be deleted. If an ID exists in both places, the phone copy is kept.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(hindi ? 'रद्द करें' : 'Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(hindi ? 'Merge Restore' : 'Merge restore')),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    final dialog = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(children: [
          const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(width: 16),
          Expanded(child: Text(hindi ? 'Cloud डेटा डाउनलोड और Merge हो रहा है…' : 'Downloading and merging cloud data…')),
        ]),
      ),
    );
    try {
      final counts = await CloudSyncService.instance.restoreMerge(data);
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
      await dialog;
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(hindi
          ? 'Restore पूरा: ${counts['customers']} ग्राहक, ${counts['bookings']} बुकिंग्स, ${counts['walks']} वॉक, ${counts['payments']} पेमेंट, ${counts['expenses']} खर्च डाउनलोड हुए।'
          : 'Restore complete: ${counts['customers']} customers, ${counts['bookings']} bookings, ${counts['walks']} walks, ${counts['payments']} payments, ${counts['expenses']} expenses downloaded.'),
        duration: const Duration(seconds: 6),
      ));
    } catch (error) {
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
      await dialog;
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${hindi ? 'Cloud Restore असफल' : 'Cloud restore failed'}: $error'),
        duration: const Duration(seconds: 6),
      ));
    }
  }

  Future<void> _showCloudStatus(BuildContext context, bool hindi) async {
    final future = AuthService.instance.syncStatus();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(hindi ? 'Cloud डेटा स्थिति' : 'Cloud data status'),
        content: SizedBox(
          width: double.maxFinite,
          child: FutureBuilder<Map<String, dynamic>>(
            future: future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const SizedBox(height: 80, child: Center(child: CircularProgressIndicator()));
              }
              if (snapshot.hasError) {
                return Text('${hindi ? 'स्थिति नहीं मिली' : 'Could not load status'}: ${snapshot.error}');
              }
              final body = snapshot.data ?? {};
              final counts = body['counts'] is Map ? Map<String, dynamic>.from(body['counts'] as Map) : <String, dynamic>{};
              final labels = hindi
                ? <String, String>{'customers':'ग्राहक','bookings':'बुकिंग्स','walks':'वॉक','routePoints':'GPS पॉइंट','payments':'पेमेंट','expenses':'खर्च'}
                : <String, String>{'customers':'Customers','bookings':'Bookings','walks':'Walks','routePoints':'GPS points','payments':'Payments','expenses':'Expenses'};
              final last = body['lastCompleteSync']?.toString();
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...labels.entries.map((entry) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(entry.value),
                    trailing: Text('${counts[entry.key] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  )),
                  const Divider(),
                  Text(
                    last == null || last.isEmpty
                      ? (hindi ? 'अभी तक कोई पूरा Sync नहीं हुआ।' : 'No completed sync recorded yet.')
                      : '${hindi ? 'आखिरी सफल Sync' : 'Last completed sync'}: $last',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(hindi ? 'बंद करें' : 'Close')),
        ],
      ),
    );
  }

  Future<void> _showDevices(BuildContext context, bool hindi) async {
    Future<List<Map<String, dynamic>>> future = AuthService.instance.devices();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(hindi ? 'आपके Login डिवाइस' : 'Your signed-in devices'),
          content: SizedBox(
            width: double.maxFinite,
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const SizedBox(height: 80, child: Center(child: CircularProgressIndicator()));
                }
                if (snapshot.hasError) {
                  return Text('${hindi ? 'लोड नहीं हुआ' : 'Could not load devices'}: ${snapshot.error}');
                }
                final devices = snapshot.data ?? [];
                if (devices.isEmpty) return Text(hindi ? 'कोई सक्रिय डिवाइस नहीं मिला।' : 'No active devices found.');
                return ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: devices.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final device = devices[index];
                      final isCurrent = device['current'] == true;
                      final name = (device['name'] ?? 'Android device').toString();
                      final lastSeen = (device['lastSeenAt'] ?? '').toString();
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(isCurrent ? Icons.phone_android : Icons.devices),
                        title: Text(name),
                        subtitle: Text(isCurrent
                            ? (hindi ? 'यह डिवाइस • अभी उपयोग में' : 'This device • Current')
                            : '${hindi ? 'अंतिम उपयोग' : 'Last active'}: ${lastSeen.isEmpty ? '-' : lastSeen}'),
                        trailing: isCurrent ? null : IconButton(
                          tooltip: hindi ? 'डिवाइस हटाएँ' : 'Revoke device',
                          icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                          onPressed: () async {
                            final id = (device['id'] ?? '').toString();
                            if (id.isEmpty) return;
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (confirmContext) => AlertDialog(
                                title: Text(hindi ? 'डिवाइस हटाएँ?' : 'Revoke device?'),
                                content: Text(hindi ? 'इस डिवाइस का Cloud Login तुरंत बंद हो जाएगा।' : 'This device will immediately lose cloud access.'),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(confirmContext, false), child: Text(hindi ? 'रद्द करें' : 'Cancel')),
                                  FilledButton(onPressed: () => Navigator.pop(confirmContext, true), child: Text(hindi ? 'हटाएँ' : 'Revoke')),
                                ],
                              ),
                            );
                            if (confirm != true) return;
                            try {
                              await AuthService.instance.revokeDevice(id);
                              setDialogState(() { future = AuthService.instance.devices(); });
                            } catch (error) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${hindi ? 'डिवाइस हटाया नहीं गया' : 'Could not revoke device'}: $error')));
                              }
                            }
                          },
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(hindi ? 'बंद करें' : 'Close')),
          ],
        ),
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


class OwnerProfileCard extends StatefulWidget {
  const OwnerProfileCard({super.key});

  @override
  State<OwnerProfileCard> createState() => _OwnerProfileCardState();
}

class _OwnerProfileCardState extends State<OwnerProfileCard> {
  static const _profileNameKey = 'dojo_walk_owner_profile_name_v1';
  static const _defaultName = 'Bapan Rajbanshi';
  String _name = _defaultName;

  @override
  void initState() {
    super.initState();
    _loadName();
  }

  Future<void> _loadName() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _name = prefs.getString(_profileNameKey) ?? _defaultName);
  }

  Future<void> _editName() async {
    final field = TextEditingController(text: _name);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Owner / Admin Profile'),
        content: TextField(
          controller: field,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'आपका नाम',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'RESET_DEFAULT'),
            child: const Text('Reset नाम'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('रद्द करें'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, field.text.trim()),
            child: const Text('सेव करें'),
          ),
        ],
      ),
    );
    field.dispose();
    if (result == null) return;
    final nextName = result == 'RESET_DEFAULT' ? _defaultName : result.trim();
    if (nextName.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profileNameKey, nextName);
    if (mounted) setState(() => _name = nextName);
  }

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const CircleAvatar(
        backgroundColor: Color(0xFFF47B20),
        child: Icon(Icons.person, color: Colors.white),
      ),
      title: const Text('Owner / Admin Profile'),
      subtitle: Text(_name),
      trailing: const Icon(Icons.edit_outlined),
      onTap: _editName,
    ),
  );
}
