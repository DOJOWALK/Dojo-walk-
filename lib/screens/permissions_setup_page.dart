import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../app/app_controller.dart';
import '../data/app_data.dart';
import '../services/walk_notification_service.dart';

class PermissionSetupGate extends StatefulWidget {
  const PermissionSetupGate({super.key, required this.controller, required this.data, required this.homeBuilder});
  final AppController controller;
  final AppData data;
  final Widget Function() homeBuilder;

  @override
  State<PermissionSetupGate> createState() => _PermissionSetupGateState();
}

class _PermissionSetupGateState extends State<PermissionSetupGate> {
  bool _loading = true;
  bool _locationGranted = false;
  bool _notificationsGranted = false;
  bool _exactAlarmsGranted = false;
  bool _locationServiceOn = false;
  bool _showHome = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => _loading = true);
    try {
      final location = await Geolocator.checkPermission();
      final serviceOn = await Geolocator.isLocationServiceEnabled();
      final notifications = await WalkNotificationService.instance.notificationsEnabled();
      final exact = await WalkNotificationService.instance.exactAlarmsEnabled();
      if (!mounted) return;
      final locationGranted = location == LocationPermission.whileInUse ||
          location == LocationPermission.always;
      final allReady = locationGranted && serviceOn && notifications && exact;
      setState(() {
        _showHome = allReady;
        _locationGranted = locationGranted;
        _locationServiceOn = serviceOn;
        _notificationsGranted = notifications;
        _exactAlarmsGranted = exact;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _message = 'Permission status could not be checked. You can retry or continue.';
      });
    }
  }

  Future<void> _requestLocation() async {
    setState(() => _message = null);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        await Geolocator.openLocationSettings();
      } else {
        final result = await Geolocator.requestPermission();
        if (result == LocationPermission.deniedForever) {
          await Geolocator.openAppSettings();
        }
      }
    } catch (e) {
      setState(() => _message = 'Could not open location permission settings: $e');
    }
    await _refresh();
  }

  Future<void> _requestNotifications() async {
    setState(() => _message = null);
    try {
      await WalkNotificationService.instance.requestNotificationPermission();
    } catch (e) {
      setState(() => _message = 'Could not request notification permission: $e');
    }
    await _refresh();
  }

  Future<void> _requestExactAlarms() async {
    setState(() => _message = null);
    try {
      await WalkNotificationService.instance.requestExactAlarmPermission();
    } catch (e) {
      setState(() => _message = 'Could not open exact alarm settings: $e');
    }
    await _refresh();
  }

  Widget _permissionTile({
    required IconData icon,
    required String title,
    required String description,
    required bool granted,
    required String action,
    required VoidCallback onPressed,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, color: const Color(0xFFF47B20), size: 28),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
            Icon(granted ? Icons.check_circle : Icons.error_outline,
                color: granted ? Colors.green : Colors.orange),
          ]),
          const SizedBox(height: 8),
          Text(description),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: granted
                ? const Chip(avatar: Icon(Icons.check, color: Colors.green, size: 18), label: Text('Enabled'))
                : FilledButton(onPressed: onPressed, child: Text(action)),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_showHome) {
      return widget.homeBuilder();
    }
    final allReady = _locationGranted && _locationServiceOn &&
        _notificationsGranted && _exactAlarmsGranted;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Walk Manager Pro setup'),
        automaticallyImplyLeading: false,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  const Icon(Icons.verified_user_outlined, size: 54, color: Color(0xFFF47B20)),
                  const SizedBox(height: 12),
                  const Text('चलिए, ऐप तैयार करते हैं',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  const Text(
                    'डिलीवरी पार्टनर ऐप की तरह, नीचे हर ज़रूरी अनुमति का स्टेटस दिखेगा। हर अनुमति के बटन पर टैप करें और Android की स्क्रीन पर Allow / अनुमति दें चुनें।',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  _permissionTile(
                    icon: Icons.location_on_outlined,
                    title: 'Location / लोकेशन',
                    description: _locationServiceOn
                        ? 'लाइव वॉक के दौरान GPS रूट और दूरी रिकॉर्ड करने के लिए While using the app अनुमति दें।'
                        : 'फोन की Location सर्विस बंद है। GPS रूट रिकॉर्ड करने के लिए इसे चालू करें।',
                    granted: _locationGranted && _locationServiceOn,
                    action: _locationServiceOn ? 'Allow location' : 'Turn on Location',
                    onPressed: _requestLocation,
                  ),
                  _permissionTile(
                    icon: Icons.notifications_active_outlined,
                    title: 'Notifications / नोटिफिकेशन',
                    description: 'वॉक से 30 मिनट पहले और वॉक शुरू न होने पर 1 मिनट बाद अलर्ट पाने के लिए।',
                    granted: _notificationsGranted,
                    action: 'Allow notifications',
                    onPressed: _requestNotifications,
                  ),
                  _permissionTile(
                    icon: Icons.alarm,
                    title: 'Alarms & reminders / सटीक अलार्म',
                    description: '7:00 की वॉक शुरू न होने पर 7:01 पर अलर्ट भेजने के लिए Android में Alarms & reminders की अनुमति दें।',
                    granted: _exactAlarmsGranted,
                    action: 'Open alarm settings',
                    onPressed: _requestExactAlarms,
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 8),
                    Text(_message!, style: const TextStyle(color: Colors.red)),
                  ],
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Refresh permission status'),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () => setState(() => _showHome = true),
                    child: Text(allReady ? 'Continue to Walk Manager Pro' : 'Continue without all permissions'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'नोट: Android की कुछ अनुमतियाँ सिस्टम Settings में जाकर ही चालू होती हैं। अनुमति न देने पर संबंधित GPS या अलर्ट सुविधा काम नहीं करेगी।',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
    );
  }
}
