import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import '../app/app_controller.dart';
import '../data/app_data.dart';
import '../data/app_repository.dart';
import '../app/app_localizations.dart';
import '../services/auth_service.dart';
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
      appBar: AppBar(title: Text(t.locale.languageCode == 'hi' ? 'Security & Privacy' : 'Security & Privacy')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(t.preferences, style: Theme.of(context).textTheme.titleLarge),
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
          const SizedBox(height: 12),
          Text(t.locale.languageCode == 'hi' ? 'ऐप लॉक' : 'App Lock', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const DeviceLockCard(),
          if (AuthService.instance.isConfigured) ...[
            const SizedBox(height: 10),
            Card(child: ListTile(
              leading: const Icon(Icons.password_outlined, color: Color(0xFF475569)),
              title: Text(t.locale.languageCode == 'hi' ? 'Account Password बदलें' : 'Change Account Password'),
              subtitle: Text(t.locale.languageCode == 'hi' ? 'Owner Login पासवर्ड अपडेट करें' : 'Update the password for your owner login'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _changePassword(context, t.locale.languageCode == 'hi'),
            )),
          ],
          const SizedBox(height: 16),
          Text(t.locale.languageCode == 'hi' ? 'डिवाइस और Login सुरक्षा' : 'Device & Login Security', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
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
          const SizedBox(height: 16),

        ],
      ),
    );
  }



  Future<void> _changePassword(BuildContext context, bool hindi) async {
    final current = TextEditingController();
    final next = TextEditingController();
    final confirm = TextEditingController();
    var saving = false;
    String? error;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(hindi ? 'Account Password बदलें' : 'Change Account Password'),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: current, obscureText: true,
                decoration: InputDecoration(labelText: hindi ? 'वर्तमान पासवर्ड' : 'Current password')),
              const SizedBox(height: 10),
              TextField(controller: next, obscureText: true,
                decoration: InputDecoration(labelText: hindi ? 'नया पासवर्ड (कम से कम 12 अक्षर)' : 'New password (at least 12 characters)')),
              const SizedBox(height: 10),
              TextField(controller: confirm, obscureText: true,
                decoration: InputDecoration(labelText: hindi ? 'नया पासवर्ड दोबारा लिखें' : 'Confirm new password')),
              if (error != null) ...[
                const SizedBox(height: 10),
                Text(error!, style: const TextStyle(color: Colors.red)),
              ],
            ],
          )),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: Text(hindi ? 'रद्द करें' : 'Cancel')),
            FilledButton(
              onPressed: saving ? null : () async {
                if (next.text.length < 12 || next.text != confirm.text) {
                  setDialogState(() => error = hindi
                      ? 'नया पासवर्ड कम से कम 12 अक्षर का हो और दोनों पासवर्ड एक जैसे हों।'
                      : 'Use at least 12 characters and make sure both new passwords match.');
                  return;
                }
                setDialogState(() { saving = true; error = null; });
                try {
                  await AuthService.instance.changeAccountPassword(
                    currentPassword: current.text,
                    newPassword: next.text,
                  );
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(hindi ? 'Account Password बदल गया।' : 'Account password changed.'),
                  ));
                } catch (e) {
                  setDialogState(() {
                    saving = false;
                    error = e.toString().replaceFirst('Exception: ', '');
                  });
                }
              },
              child: Text(saving ? (hindi ? 'सेव हो रहा है…' : 'Saving…') : (hindi ? 'अपडेट करें' : 'Update')),
            ),
          ],
        ),
      ),
    );
    current.dispose();
    next.dispose();
    confirm.dispose();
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
  String _name = AppRepository.defaultOwnerProfileName;
  String _email = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var displayName = await AppRepository.instance.loadOwnerProfileName();
    String email = '';
    try {
      final profile = await AuthService.instance.ownerProfile();
      email = (profile['email'] ?? '').toString();
      final cloudName = (profile['ownerName'] ?? '').toString().trim();
      if (cloudName.isNotEmpty) {
        displayName = cloudName;
        await AppRepository.instance.saveOwnerProfileName(cloudName);
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _name = displayName;
      _email = email;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: ListTile(
      leading: const OwnerAvatar(radius: 22),
      title: const Text('Owner Profile'),
      subtitle: Text(_loading
          ? _name
          : _email.isEmpty ? _name : '$_name\n$_email'),
      isThreeLine: !_loading && _email.isNotEmpty,
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () async {
        await Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => const OwnerProfilePage(),
        ));
        _load();
      },
    ),
  );
}

class OwnerProfilePage extends StatefulWidget {
  const OwnerProfilePage({super.key});

  @override
  State<OwnerProfilePage> createState() => _OwnerProfilePageState();
}

class _OwnerProfilePageState extends State<OwnerProfilePage> {
  final _name = TextEditingController();
  final _password = TextEditingController();
  String _email = '';
  String _phone = '';
  bool _loading = true;
  bool _saving = false;
  bool _obscurePassword = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final profile = await AuthService.instance.ownerProfile();
      _name.text = (profile['ownerName'] ?? '').toString();
      if (_name.text.trim().isEmpty) {
        _name.text = await AppRepository.instance.loadOwnerProfileName();
      }
      _phone = (profile['phone'] ?? '').toString();
      _email = (profile['email'] ?? '').toString();
    } catch (error) {
      _error = error.toString().replaceFirst('Exception: ', '');
      _name.text = await AppRepository.instance.loadOwnerProfileName();
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'नाम जरूरी है।');
      return;
    }
    if (_password.text.isEmpty) {
      setState(() => _error = 'नाम सेव करने के लिए वर्तमान अकाउंट पासवर्ड डालें।');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      final profile = await AuthService.instance.updateOwnerProfile(
        ownerName: _name.text,
        currentPassword: _password.text,
      );
      final savedName = (profile['ownerName'] ?? _name.text).toString();
      await AppRepository.instance.saveOwnerProfileName(savedName);
      _password.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(Localizations.localeOf(context).languageCode == 'hi'
            ? 'Owner Profile Cloud में सेव हो गई।'
            : 'Owner profile saved to Cloud.'),
      ));
      setState(() => _saving = false);
    } catch (error) {
      if (mounted) setState(() {
        _saving = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'Owner Profile' : 'Owner Profile')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Center(child: OwnerAvatar(radius: 54)),
                const SizedBox(height: 12),
                Text(hi ? 'आपकी Owner जानकारी' : 'Your owner account details',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 20),
                TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: hi ? 'आपका नाम' : 'Owner name',
                    prefixIcon: const Icon(Icons.person_outline),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Card(child: ListTile(
                  leading: const Icon(Icons.phone_outlined),
                  title: Text(hi ? 'मोबाइल नंबर' : 'Mobile number'),
                  subtitle: Text(_phone.isEmpty ? (hi ? 'सेट नहीं है' : 'Not set') : _phone),
                )),
                Card(child: ListTile(
                  leading: const Icon(Icons.email_outlined),
                  title: Text(hi ? 'Login ईमेल' : 'Login email'),
                  subtitle: Text(_email.isEmpty ? '-' : _email),
                )),
                const SizedBox(height: 8),
                Text(
                  hi
                      ? 'मोबाइल और ईमेल बदलने के लिए OTP सत्यापन जरूरी है। अभी OTP सेवा उपलब्ध नहीं है, इसलिए ये विवरण केवल देखे जा सकते हैं। Profile Photo और File Upload भी अभी उपलब्ध नहीं हैं।'
                      : 'Changing mobile or email requires OTP verification. OTP is not configured, so these details are view-only for now. Profile photo and file upload are not available.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _password,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: hi ? 'वर्तमान अकाउंट पासवर्ड' : 'Current account password',
                    helperText: hi ? 'Owner नाम सेव करने के लिए पुष्टि जरूरी है।' : 'Required to confirm the owner name change.',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                      icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                ],
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_outlined),
                  label: Text(_saving ? (hi ? 'सेव हो रहा है…' : 'Saving…') : (hi ? 'नाम सेव करें' : 'Save name')),
                ),
              ],
            ),
    );
  }
}


class OwnerAvatar extends StatelessWidget {
  const OwnerAvatar({super.key, this.radius = 24});
  final double radius;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: radius * 2,
    height: radius * 2,
    child: ClipOval(
      child: CustomPaint(
        painter: _OwnerAvatarPainter(),
        size: Size.square(radius * 2),
      ),
    ),
  );
}

class _OwnerAvatarPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 100;
    canvas.save();
    canvas.scale(scale);
    final yellow = Paint()..color = const Color(0xFFF5E91B);
    final hair = Paint()..color = const Color(0xFF382A25);
    final skin = Paint()..color = const Color(0xFFFFC17D);
    final ear = Paint()..color = const Color(0xFFFFA65C);
    final orange = Paint()..color = const Color(0xFFF47719);
    final collar = Paint()..color = const Color(0xFFFF9662);
    final white = Paint()..color = const Color(0xFFF8F8FC);
    final dark = Paint()..color = const Color(0xFF252525);

    canvas.drawCircle(const Offset(50, 50), 50, yellow);
    // Orange jacket and white shirt.
    final jacket = Path()
      ..moveTo(8, 100)..lineTo(13, 82)..quadraticBezierTo(20, 72, 36, 71)
      ..lineTo(64, 71)..quadraticBezierTo(82, 72, 88, 82)..lineTo(94, 100)..close();
    canvas.drawPath(jacket, orange);
    canvas.drawPath(Path()..moveTo(39, 69)..lineTo(61, 69)..lineTo(62, 100)..lineTo(38, 100)..close(), white);
    canvas.drawPath(Path()..moveTo(35, 69)..lineTo(43, 74)..lineTo(39, 87)..lineTo(30, 77)..close(), collar);
    canvas.drawPath(Path()..moveTo(65, 69)..lineTo(57, 74)..lineTo(61, 87)..lineTo(70, 77)..close(), collar);

    // Neck, ears and face.
    canvas.drawRect(const Rect.fromLTRB(43, 62, 57, 79), skin);
    canvas.drawOval(const Rect.fromLTRB(25, 37, 36, 57), ear);
    canvas.drawOval(const Rect.fromLTRB(64, 37, 75, 57), ear);
    canvas.drawOval(const Rect.fromLTRB(30, 20, 70, 72), skin);

    // Hair silhouette and swept fringe.
    final hairShape = Path()
      ..moveTo(29, 44)..quadraticBezierTo(23, 28, 31, 18)
      ..quadraticBezierTo(36, 5, 49, 12)
      ..quadraticBezierTo(62, 5, 70, 19)
      ..quadraticBezierTo(78, 29, 70, 47)
      ..lineTo(67, 31)..quadraticBezierTo(57, 39, 47, 31)
      ..quadraticBezierTo(38, 40, 31, 35)..close();
    canvas.drawPath(hairShape, hair);

    // Eyes, brows, nose and smile.
    final brow = Paint()..color = hair..strokeWidth = 3.4..strokeCap = StrokeCap.round..style = PaintingStyle.stroke;
    canvas.drawLine(const Offset(39, 42), const Offset(46, 41), brow);
    canvas.drawLine(const Offset(55, 41), const Offset(62, 42), brow);
    canvas.drawCircle(const Offset(41, 49), 2.1, dark);
    canvas.drawCircle(const Offset(59, 49), 2.1, dark);
    final nose = Paint()..color = const Color(0xFFED9747)..strokeWidth = 2.2..strokeCap = StrokeCap.round..style = PaintingStyle.stroke;
    canvas.drawLine(const Offset(50, 49), const Offset(49, 55), nose);
    final smile = Paint()..color = dark.color..strokeWidth = 2.2..strokeCap = StrokeCap.round..style = PaintingStyle.stroke;
    canvas.drawArc(const Rect.fromLTRB(42, 54, 58, 64), 0.15, 2.85, false, smile);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OwnerAvatarPainter oldDelegate) => false;
}
