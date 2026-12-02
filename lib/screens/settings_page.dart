import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:local_auth/local_auth.dart';
import '../app/app_controller.dart';
import '../data/app_data.dart';
import '../app/app_localizations.dart';
import '../services/auth_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/device_lock_service.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.controller, required this.data, this.onLogout});
  final AppController controller;
  final AppData data;
  final Future<void> Function()? onLogout;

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
          const DeviceLockCard(),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: const Icon(Icons.language),
              title: Text(t.language),
              subtitle: Text(t.languageHelp),
              trailing: DropdownButton<String>(
                value: controller.locale?.languageCode ?? 'system',
                underline: const SizedBox.shrink(),
                items: [
                  DropdownMenuItem(value: 'system', child: Text(t.followPhone)),
                  DropdownMenuItem(value: 'en', child: Text(t.english)),
                  DropdownMenuItem(value: 'hi', child: Text(t.hindi)),
                ],
                onChanged: (value) {
                  if (value != null) controller.setLanguage(value == 'system' ? null : value);
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (AuthService.instance.isConfigured)
            Card(
              child: ListTile(
                leading: const Icon(Icons.cloud_done_outlined, color: Color(0xFF475569)),
                title: Text(t.locale.languageCode == 'hi' ? 'Cloud डेटा स्थिति' : 'Cloud data status'),
                subtitle: Text(t.locale.languageCode == 'hi' ? 'लोकल और Cloud रिकॉर्ड मिलाएँ, Sync की समस्या देखें' : 'Compare local and Cloud records and inspect sync issues'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showCloudStatus(context, t.locale.languageCode == 'hi'),
              ),
            ),
          if (AuthService.instance.isConfigured)
            Card(
              child: ListTile(
                leading: const Icon(Icons.devices_other, color: Color(0xFF475569)),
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
                  if (confirm == true) {
                    try {
                      await onLogout!();
                      if (context.mounted) Navigator.of(context).pop();
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(t.locale.languageCode == 'hi'
                            ? 'Logout पूरा नहीं हो पाया। कृपया दोबारा कोशिश करें।'
                            : 'Sign out could not be completed. Please try again.'),
                        ));
                      }
                    }
                  }
                },
              ),
            ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: const Icon(Icons.palette_outlined),
              title: Text(t.theme),
              subtitle: Text(t.themeHelp),
              trailing: DropdownButton<ThemeMode>(
                value: controller.themeMode,
                underline: const SizedBox.shrink(),
                items: [
                  DropdownMenuItem(value: ThemeMode.system, child: Text(t.system)),
                  DropdownMenuItem(value: ThemeMode.light, child: Text(t.light)),
                  DropdownMenuItem(value: ThemeMode.dark, child: Text(t.dark)),
                ],
                onChanged: (value) { if (value != null) controller.setTheme(value); },
              ),
            ),
          ),
        ],
      ),
    );
  }



  Future<void> _showCloudStatus(BuildContext context, bool hindi) async {
    final future = CloudSyncService.instance.statusSnapshot(data);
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
                ? <String, String>{'customers':'ग्राहक','bookings':'बुकिंग्स','walks':'वॉक','routePoints':'GPS पॉइंट','payments':'पेमेंट','expenses':'खर्च','deletions':'हटाए गए रिकॉर्ड'}
                : <String, String>{'customers':'Customers','bookings':'Bookings','walks':'Walks','routePoints':'GPS points','payments':'Payments','expenses':'Expenses','deletions':'Deleted records'};
              final last = body['lastCompleteSync']?.toString();
              final local = body['localCounts'] is Map ? Map<String, dynamic>.from(body['localCounts'] as Map) : <String, dynamic>{};
              final differences = body['differences'] is Map ? Map<String, dynamic>.from(body['differences'] as Map) : <String, dynamic>{};
              final attempt = body['lastAttempt'] is Map ? Map<String, dynamic>.from(body['lastAttempt'] as Map) : <String, dynamic>{};
              return ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 430),
                child: SingleChildScrollView(child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(hindi ? 'लोकल बनाम Cloud रिकॉर्ड' : 'Local vs Cloud records', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 6),
                    ...labels.entries.map((entry) {
                      final cloudValue = (counts[entry.key] as num?)?.toInt() ?? 0;
                      final localValue = (local[entry.key] as num?)?.toInt();
                      final mismatch = differences.containsKey(entry.key);
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(entry.value),
                        subtitle: localValue == null ? null : Text('${hindi ? 'लोकल' : 'Local'}: $localValue'),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text('${hindi ? 'Cloud' : 'Cloud'}: $cloudValue', style: const TextStyle(fontWeight: FontWeight.w700)),
                          if (mismatch) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 18),
                          ],
                        ]),
                      );
                    }),
                    const Divider(),
                    if (differences.isEmpty)
                      Text(hindi ? 'रिकॉर्ड संख्या मेल खाती है।' : 'Record counts match.', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.w600))
                    else ...[
                      Text(hindi ? 'रिकॉर्ड संख्या में अंतर' : 'Record count differences', style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.w700)),
                      ...differences.entries.map((entry) {
                        final value = Map<String, dynamic>.from(entry.value as Map);
                        return Text('${labels[entry.key] ?? entry.key}: ${hindi ? 'लोकल' : 'Local'} ${value['local']} / Cloud ${value['cloud']}');
                      }),
                    ],
                    const Divider(),
                    Text(last == null || last.isEmpty
                      ? (hindi ? 'Cloud पर अभी तक कोई पूरा Sync दर्ज नहीं है।' : 'No completed cloud sync recorded yet.')
                      : '${hindi ? 'आखिरी पूरा Cloud Sync' : 'Last completed cloud sync'}: $last',
                      style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 8),
                    Text(attempt.isEmpty
                      ? (hindi ? 'इस ऐप संस्करण में Sync प्रयास का विवरण अभी उपलब्ध नहीं है।' : 'No local sync attempt has been recorded yet.')
                      : '${hindi ? 'आखिरी Sync प्रयास' : 'Last sync attempt'}: ${attempt['at'] ?? '-'} • ${attempt['success'] == true ? (hindi ? 'सफल' : 'Success') : (hindi ? 'असफल' : 'Failed')}',
                      style: Theme.of(context).textTheme.bodySmall),
                    if (attempt['success'] == false && attempt['message'] != null) ...[
                      const SizedBox(height: 4),
                      Text(attempt['message'].toString(), style: const TextStyle(color: Colors.red), maxLines: 3, overflow: TextOverflow.ellipsis),
                    ],
                  ],
                )),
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

}


class DeviceLockCard extends StatefulWidget {
  const DeviceLockCard({super.key});
  @override
  State<DeviceLockCard> createState() => _DeviceLockCardState();
}

class _DeviceLockCardState extends State<DeviceLockCard> {
  final LocalAuthentication _auth = LocalAuthentication();
  bool _enabled = false;
  bool _supported = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final enabled = await DeviceLockService.load();
    var supported = false;
    try {
      supported = await _auth.isDeviceSupported();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _supported = supported;
      _loading = false;
    });
  }

  Future<void> _change(bool value) async {
    if (_loading) return;
    if (value && !_supported) {
      final hi = Localizations.localeOf(context).languageCode == 'hi';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        hi ? 'पहले फ़ोन में Screen Lock (PIN/Pattern/Fingerprint) सेट करें।'
           : 'Set a phone screen lock (PIN, pattern or biometrics) first.')));
      return;
    }
    setState(() => _loading = true);
    try {
      if (_supported) {
        final verified = await _auth.authenticate(
          localizedReason: value
            ? 'Confirm to enable DOJO WALK App Lock'
            : 'Confirm to disable DOJO WALK App Lock',
          options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
        );
        if (!verified) throw Exception('Authentication was not completed');
      }
      await DeviceLockService.setEnabled(value);
      if (mounted) setState(() { _enabled = value; _loading = false; });
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        final hi = Localizations.localeOf(context).languageCode == 'hi';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
          hi ? 'डिवाइस सत्यापन पूरा नहीं हुआ। App Lock में बदलाव नहीं किया गया।'
             : 'Device verification did not complete. App Lock was not changed.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Card(
      child: SwitchListTile(
        secondary: const Icon(Icons.fingerprint, color: Color(0xFF475569)),
        title: Text(hi ? 'PIN / Fingerprint / Phone Lock' : 'PIN / Fingerprint / Phone Lock'),
        subtitle: Text(_loading
          ? (hi ? 'जाँच हो रही है…' : 'Checking device security…')
          : _supported
            ? (hi ? 'ऐप खोलने या वापस आने पर फ़ोन PIN, Pattern, Fingerprint या Face से अनलॉक करें।'
                 : 'Unlock with phone PIN, pattern, fingerprint or face when opening or returning to the app.')
            : (hi ? 'इस फ़ोन पर Screen Lock उपलब्ध नहीं है। पहले Android Settings में Screen Lock सेट करें।'
                 : 'Device screen lock is unavailable. Set one in Android Settings first.')),
        value: _enabled,
        onChanged: _loading ? null : _change,
      ),
    );
  }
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
        backgroundColor: Color(0xFF475569),
        child: Icon(Icons.person, color: Colors.white),
      ),
      title: const Text('Owner / Admin Profile'),
      subtitle: Text(_name),
      trailing: const Icon(Icons.edit_outlined),
      onTap: _editName,
    ),
  );
}
