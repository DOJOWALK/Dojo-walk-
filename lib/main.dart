import 'dart:async';
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:geolocator/geolocator.dart';
import 'app/app_controller.dart';
import 'app/app_localizations.dart';
import 'data/app_data.dart';
import 'data/app_repository.dart';
import 'screens/app_pages.dart';
import 'screens/reports_page.dart';
import 'screens/settings_page.dart';
import 'screens/notifications_page.dart';
import 'services/walk_gps_tracker.dart';
import 'services/walk_notification_service.dart';
import 'services/auth_service.dart';
import 'screens/login_page.dart';
import 'screens/premium_dashboard_page.dart';
import 'screens/walk_history_page.dart';
import 'screens/finance_page.dart';
import 'screens/billing_management_page.dart';
import 'services/device_lock_service.dart';
import 'utils/business_time.dart';

const brandOrange = Color(0xFFF47B20);
const brandSlate = Color(0xFF475569);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  BusinessTime.initialize();
  final controller = AppController();
  final data = AppData();
  await controller.load();
  runApp(WalkManagerProApp(controller: controller, data: data));
}

class WalkManagerProApp extends StatelessWidget {
  const WalkManagerProApp({super.key, required this.controller, required this.data});
  final AppController controller;
  final AppData data;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) => MaterialApp(
      title: 'DOJO WALK',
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
      home: AuthGate(controller: controller, data: data),
    ),
  );

  ThemeData _buildTheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: brandOrange, brightness: brightness).copyWith(
        secondary: brandSlate,
        tertiary: brandSlate,
      ),
      scaffoldBackgroundColor: dark ? const Color(0xFF121820) : const Color(0xFFF5F6F8),
      appBarTheme: AppBarTheme(
        backgroundColor: brandOrange,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: dark ? const Color(0xFF202A35) : Colors.white,
        indicatorColor: brandSlate.withValues(alpha: 0.12),
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: states.contains(WidgetState.selected) ? brandSlate : const Color(0xFF64748B),
        )),
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? brandSlate : null,
        )),
      ),
      cardTheme: CardThemeData(
        color: dark ? const Color(0xFF202A35) : Colors.white,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: dark ? Colors.white10 : const Color(0xFFE9EBEF))),
      ),
    );
  }
}


class DojoLoadingScreen extends StatelessWidget {
  const DojoLoadingScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: Color(0xFFF5F6F8),
    body: DojoLoadingContent(),
  );
}

class DojoLoadingContent extends StatelessWidget {
  const DojoLoadingContent({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('DOJO WALK', style: TextStyle(
          color: brandOrange, fontSize: 23, fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        )),
        const SizedBox(height: 18),
        const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(
          strokeWidth: 3, color: brandOrange,
        )),
      ],
    ),
  );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller, required this.data, required this.onLogout});
  final AppController controller;
  final AppData data;
  final Future<void> Function() onLogout;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int index = 0;
  bool _startingWalk = false;

  Future<void> _start(WalkCustomer customer, DateTime at) async {
    if (_startingWalk) return;
    final hi = AppLocalizations.of(context).locale.languageCode == 'hi';
    if (widget.data.activeWalk != null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(hi
            ? 'पहले मौजूदा वॉक पूरी करें, फिर दूसरी वॉक शुरू कर सकते हैं।'
            : 'Finish the current walk before starting another one.'),
        action: SnackBarAction(
          label: hi ? 'मौजूदा वॉक खोलें' : 'Open walk',
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => LiveWalkPage(data: widget.data))),
        ),
      ));
      return;
    }
    final walkName = customer.petName.isEmpty ? customer.name : customer.petName;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(hi ? 'वॉक शुरू करें?' : 'Start this walk?'),
        content: Text(hi ? walkName + ' की वॉक अभी शुरू होगी। क्या आप जारी रखना चाहते हैं?' : 'The walk for ' + walkName + ' will start now. Do you want to continue?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(hi ? 'रद्द करें' : 'Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(hi ? 'हाँ, शुरू करें' : 'Confirm start')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (!mounted) return;
      final openSettings = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(hi ? 'लोकेशन चालू करें' : 'Turn on Location'),
          content: Text(hi
              ? 'लाइव वॉक के लिए फोन की लोकेशन जरूरी है। Android Settings में Location चालू करें और फिर ऐप पर लौटें।'
              : 'Live Walk needs your phone location. Turn on Location in Android Settings, then return to the app.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(hi ? 'अभी नहीं' : 'Not now'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(hi ? 'सेटिंग खोलें' : 'Open Settings'),
            ),
          ],
        ),
      );
      if (openSettings == true) {
        await Geolocator.openLocationSettings();
      }
      return;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      if (!mounted) return;
      final openSettings = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(hi ? 'लोकेशन अनुमति जरूरी है' : 'Location permission needed'),
          content: Text(permission == LocationPermission.deniedForever
              ? (hi
                  ? 'वॉक का रूट रिकॉर्ड करने के लिए Android Settings > Apps > DOJO WALK > Permissions > Location खोलें और “Allow only while using the app” चुनें।'
                  : 'To record the walk route, open Android Settings > Apps > DOJO WALK > Permissions > Location, then choose “Allow only while using the app”.')
              : (hi
                  ? 'DOJO WALK को यह वॉक रिकॉर्ड करने देने के लिए Android के पूछने पर Location की अनुमति दें।'
                  : 'Allow Location when Android asks so DOJO WALK can record this walk.')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(hi ? 'अभी नहीं' : 'Not now'),
            ),
            if (permission == LocationPermission.deniedForever)
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(hi ? 'सेटिंग खोलें' : 'Open Settings'),
              ),
          ],
        ),
      );
      if (openSettings == true) {
        await Geolocator.openAppSettings();
      }
      return;
    }

    if (_startingWalk) return;
    setState(() => _startingWalk = true);
    final progressDialog = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        content: Row(children: [
          const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 16),
          Expanded(child: Text(hi ? 'Cloud पर वॉक शुरू होने की पुष्टि हो रही है…' : 'Confirming walk start with Cloud…')),
        ]),
      ),
    );
    var started = false;
    try {
      await AppRepository.instance.startWalk(widget.data, customer, at);
      started = true;
    } catch (error) {
      if (mounted) {
        if (error is StateError) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(error.message.toString()),
            duration: const Duration(seconds: 7),
          ));
        } else {
          final online = await AuthService.hasInternetAccess();
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(!online
              ? (hi ? 'इंटरनेट कनेक्शन नहीं है। वॉक शुरू होने की Cloud पुष्टि नहीं मिली। इंटरनेट चालू करके इसी वॉक को Retry करें।' : 'No internet connection. Cloud has not confirmed the walk start. Turn on internet and retry this same walk.')
              : (hi ? 'DOJO WALK Cloud Server से पुष्टि नहीं मिली। कृपया इसी वॉक को दोबारा Retry करें।' : 'DOJO WALK Cloud Server did not confirm the start. Please retry this same walk.')),
            duration: const Duration(seconds: 7),
          ));
        }
      }
    } finally {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        setState(() => _startingWalk = false);
      }
      unawaited(progressDialog.then<void>((_) {}));
    }
    if (!started || !mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => LiveWalkPage(data: widget.data)),
    );
  }

  Future<void> _confirmManageLogout() async {
    final hi = AppLocalizations.of(context).locale.languageCode == 'hi';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(hi ? 'Logout करें?' : 'Sign out?'),
        content: Text(hi
            ? 'इस डिवाइस का Cloud Session बंद हो जाएगा।'
            : 'This device cloud session will be revoked.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(hi ? 'रद्द करें' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(hi ? 'Logout' : 'Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.onLogout();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(hi
              ? 'Logout पूरा नहीं हो पाया। कृपया दोबारा कोशिश करें।'
              : 'Sign out could not be completed. Please try again.'),
        ));
      }
    }
  }

  void _openManageDestination(BuildContext context, String destination) {
    final hi = AppLocalizations.of(context).locale.languageCode == 'hi';
    Widget page;
    switch (destination) {
      case 'finance':
        page = FinancePage(appData: widget.data);
        break;
      case 'bookings':
        page = Scaffold(
          appBar: AppBar(title: Text(hi ? 'बुकिंग्स' : 'Bookings')),
          body: BookingsPage(data: widget.data),
        );
        break;
      case 'pricing':
        page = BillingManagementPage(data: widget.data, initialTab: 1);
        break;
      case 'billing':
        page = BillingManagementPage(data: widget.data, initialTab: 2);
        break;
      case 'rules':
        page = BillingManagementPage(data: widget.data, initialTab: 4);
        break;
      case 'reports':
        page = ReportsPage(data: widget.data);
        break;
      case 'settings':
        page = SettingsPage(
          controller: widget.controller,
          data: widget.data,
          onLogout: widget.onLogout,
        );
        break;
      default:
        return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  Widget _manageTile(BuildContext context, IconData icon, String title,
      String subtitle, VoidCallback onTap) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: brandOrange.withValues(alpha: dark ? 0.18 : 0.10),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: brandOrange, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 3),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            )),
            Icon(Icons.chevron_right_rounded, color: Theme.of(context).colorScheme.secondary),
          ]),
        ),
      ),
    );
  }

  Widget _buildManagePage(BuildContext context) {
    final hi = AppLocalizations.of(context).locale.languageCode == 'hi';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
      children: [
        Text(hi ? 'मैनेज' : 'Manage',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        Text(
          hi ? 'अपने रोज़ के काम और रिकॉर्ड क्रम से मैनेज करें।'
             : 'Manage your daily work and records in a practical order.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 18),
        const OwnerProfileCard(),
        const SizedBox(height: 10),
        _manageTile(context, Icons.event_note_rounded,
          hi ? 'बुकिंग्स' : 'Bookings',
          hi ? 'ग्राहकों की बुकिंग और प्लान मैनेज करें' : 'Manage customer bookings and plans',
          () => _openManageDestination(context, 'bookings')),
        const SizedBox(height: 10),
        _manageTile(context, Icons.account_balance_wallet_outlined,
          hi ? 'फाइनेंस' : 'Finance',
          hi ? 'कमाई, पेमेंट और बकाया देखें' : 'View earnings, payments and dues',
          () => _openManageDestination(context, 'finance')),
        const SizedBox(height: 10),
        _manageTile(context, Icons.receipt_long_outlined,
          hi ? 'बिलिंग और प्राइसिंग' : 'Billing & Pricing',
          hi ? 'Plans, discounts, invoices और बकाया मैनेज करें' : 'Manage plans, discounts, invoices and dues',
          () => _openManageDestination(context, 'billing')),
        const SizedBox(height: 10),
        _manageTile(context, Icons.analytics_outlined,
          hi ? 'रिपोर्ट' : 'Reports',
          hi ? 'वॉक और बिज़नेस की रिपोर्ट देखें' : 'Review walk and business reports',
          () => _openManageDestination(context, 'reports')),
        const SizedBox(height: 10),
        _manageTile(context, Icons.settings_outlined,
          hi ? 'सेटिंग्स' : 'Settings',
          hi ? 'भाषा, थीम और सुरक्षा सेटिंग्स' : 'Language, theme and security preferences',
          () => _openManageDestination(context, 'settings')),
        if (AuthService.instance.isConfigured) ...[
          const SizedBox(height: 10),
          _manageTile(context, Icons.logout_rounded,
            hi ? 'लॉगआउट' : 'Log out',
            hi ? 'इस डिवाइस से Cloud अकाउंट साइन आउट करें' : 'Sign out of the cloud account on this device',
            _confirmManageLogout),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return AnimatedBuilder(
      animation: widget.data,
      builder: (context, _) {
        final pages = [
          PremiumDashboardPage(data: widget.data, start: _start),
          CustomersPage(data: widget.data),
          BookingsPage(data: widget.data),
          WalkHistoryPage(data: widget.data, start: _start),
        ];
        final pageIndex = index == 0 ? 0 : index == 1 ? 1 : index == 3 ? 2 : 3;
        final active = widget.data.activeWalk;
        return Scaffold(
          drawerEnableOpenDragGesture: true,
          drawer: Drawer(
            child: SafeArea(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 12, 12, 4),
                    child: OwnerProfileCard(),
                  ),
                  const Divider(height: 1),
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                    color: brandOrange,
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.pets_rounded, color: Colors.white, size: 30),
                        SizedBox(height: 10),
                        Text('DOJO WALK', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                        Text('Menu', style: TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.event_note_outlined),
                    title: Text(t.locale.languageCode == 'hi' ? 'बुकिंग्स' : 'Bookings'),
                    subtitle: Text(t.locale.languageCode == 'hi' ? 'सभी ग्राहक बुकिंग और प्लान देखें' : 'View all customer bookings and plans'),
                    onTap: () { Navigator.pop(context); _openManageDestination(context, 'bookings'); },
                  ),
                  ListTile(
                    leading: const Icon(Icons.sell_outlined),
                    title: Text(t.locale.languageCode == 'hi' ? 'Pricing & Plans' : 'Pricing & Plans'),
                    subtitle: Text(t.locale.languageCode == 'hi' ? 'मासिक और अस्थायी प्लान की कीमतें मैनेज करें' : 'Manage monthly and temporary plan pricing'),
                    onTap: () { Navigator.pop(context); _openManageDestination(context, 'pricing'); },
                  ),
                  ListTile(
                    leading: const Icon(Icons.receipt_long_outlined),
                    title: Text(t.locale.languageCode == 'hi' ? 'Billing & Invoices' : 'Billing & Invoices'),
                    onTap: () { Navigator.pop(context); _openManageDestination(context, 'billing'); },
                  ),
                  ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: Text(t.locale.languageCode == 'hi' ? 'Payments & Collections' : 'Payments & Collections'),
                    onTap: () { Navigator.pop(context); _openManageDestination(context, 'finance'); },
                  ),
                  ListTile(
                    leading: const Icon(Icons.local_offer_outlined),
                    title: Text(t.locale.languageCode == 'hi' ? 'Discounts & Coupons' : 'Discounts & Coupons'),
                    onTap: () { Navigator.pop(context); _openManageDestination(context, 'rules'); },
                  ),
                  ListTile(
                    leading: const Icon(Icons.event_busy_outlined),
                    title: Text(t.locale.languageCode == 'hi' ? 'Holidays & Service Settings' : 'Holidays & Service Settings'),
                    onTap: () { Navigator.pop(context); _openManageDestination(context, 'rules'); },
                  ),
                  ListTile(
                    leading: const Icon(Icons.analytics_outlined),
                    title: Text(t.locale.languageCode == 'hi' ? 'Reports & Analytics' : 'Reports & Analytics'),
                    onTap: () { Navigator.pop(context); _openManageDestination(context, 'reports'); },
                  ),
                  ListTile(
                    leading: const Icon(Icons.settings_outlined),
                    title: Text(t.locale.languageCode == 'hi' ? 'Security & Privacy' : 'Security & Privacy'),
                    onTap: () { Navigator.pop(context); _openManageDestination(context, 'settings'); },
                  ),
                  if (AuthService.instance.isConfigured)
                    ListTile(
                      leading: const Icon(Icons.logout_rounded),
                      title: Text(t.locale.languageCode == 'hi' ? 'लॉगआउट' : 'Log out'),
                      onTap: () { Navigator.pop(context); _confirmManageLogout(); },
                    ),
                ],
              ),
            ),
          ),
          appBar: AppBar(
            title: const Text('DOJO WALK', style: TextStyle(fontWeight: FontWeight.w800)),
            actions: [
              IconButton(
                tooltip: t.locale.languageCode == 'hi' ? 'जरूरी अलर्ट' : 'Important alerts',
                icon: const Icon(Icons.notifications_outlined),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => NotificationsPage(data: widget.data),
                )),
              ),
              Builder(
                builder: (menuContext) => IconButton(
                  tooltip: t.locale.languageCode == 'hi' ? 'मेनू खोलें' : 'Open menu',
                  icon: const Icon(Icons.menu_rounded),
                  onPressed: () => Scaffold.of(menuContext).openDrawer(),
                ),
              ),
            ],
          ),
          body: Column(children: [
            Expanded(child: IndexedStack(
              index: pageIndex,
              children: pages,
            )),
            if (active != null)
              Material(
                color: Theme.of(context).colorScheme.surface,
                child: InkWell(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => LiveWalkPage(data: widget.data))),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: Color(0x33777777)))),
                    child: Row(children: [
                      const Icon(Icons.circle, color: Colors.green, size: 12),
                      const SizedBox(width: 10),
                      const Icon(Icons.directions_walk, color: brandOrange),
                      const SizedBox(width: 10),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(active.petName, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(t.locale.languageCode == 'hi' ? 'लाइव वॉक • वापस जाने के लिए टैप करें' : 'Live walk • Tap to return',
                          style: Theme.of(context).textTheme.bodySmall),
                      ])),
                      const Icon(Icons.chevron_right),
                    ]),
                  ),
                ),
              ),
          ]),
          bottomNavigationBar: NavigationBar(
            height: 72,
            backgroundColor: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF202A35)
                : Colors.white,
            labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: states.contains(WidgetState.selected) ? brandSlate : const Color(0xFF64748B),
            )),
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            indicatorColor: Colors.transparent,
            selectedIndex: index,
            onDestinationSelected: (value) {
              if (value == 2) {
                openAddCustomerSearch(context, widget.data);
              } else {
                setState(() => index = value);
              }
            },
            destinations: [
              NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: t.home),
              NavigationDestination(icon: const Icon(Icons.people_outline), selectedIcon: const Icon(Icons.people), label: t.customers),
              NavigationDestination(
                icon: const Icon(Icons.person_add_alt_1, color: brandOrange, size: 22),
                selectedIcon: const Icon(Icons.person_add_alt_1, color: brandOrange, size: 22),
                label: t.locale.languageCode == 'hi' ? 'जोड़ें' : 'Add',
                tooltip: t.locale.languageCode == 'hi' ? 'ग्राहक जोड़ें' : 'Add Customer',
              ),
              NavigationDestination(icon: const Icon(Icons.event_note_outlined), selectedIcon: const Icon(Icons.event_note), label: t.locale.languageCode == 'hi' ? 'बुकिंग्स' : 'Bookings'),
              NavigationDestination(icon: const Icon(Icons.pets_outlined), selectedIcon: const Icon(Icons.pets), label: t.locale.languageCode == 'hi' ? 'वॉक हिस्ट्री' : 'Walk History'),
            ],
          ),
        );
      },
    );
  }
}

class CloudBootstrap extends StatefulWidget {
  const CloudBootstrap({super.key, required this.controller, required this.data});
  final AppController controller;
  final AppData data;
  @override
  State<CloudBootstrap> createState() => _CloudBootstrapState();
}

class _CloudBootstrapState extends State<CloudBootstrap> {
  late Future<Map<String, int>> _load;
  @override
  void initState() {
    super.initState();
    _load = _loadCloud();
  }
  Future<Map<String, int>> _loadCloud() async {
    try {
      final result = await AppRepository.instance.loadCloudOnly(widget.data);
      if (widget.data.activeWalk != null) {
        await WalkGpsTracker.instance.start(widget.data, requestPermission: false);
      }
      await WalkNotificationService.instance.sync(widget.data);
      return result;
    } catch (_) {
      if (!await AuthService.hasInternetAccess()) {
        throw const NoInternetException();
      }
      rethrow;
    }
  }
  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, int>>(
    future: _load,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const DojoLoadingScreen();
      }
      if (snapshot.hasError) {
        final hi = Localizations.localeOf(context).languageCode == 'hi';
        final offline = snapshot.error is NoInternetException;
        return Scaffold(
          appBar: AppBar(title: const Text('DOJO WALK')),
          body: Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.cloud_off, size: 56, color: Color(0xFF475569)),
              const SizedBox(height: 16),
              Text(offline
                ? (hi ? 'इंटरनेट कनेक्शन नहीं है।' : 'No internet connection.')
                : (hi ? 'इंटरनेट चालू है, लेकिन DOJO WALK Cloud Server से जुड़ नहीं पाया।' : 'Internet is available, but DOJO WALK Cloud Server could not be reached.'),
                textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 10),
              Text(offline
                ? (hi ? 'कृपया इंटरनेट चालू करके दोबारा कोशिश करें। कोई लोकल बिज़नेस डेटा नहीं दिखाया जाएगा।' : 'Turn on internet and retry. Local business data will not be shown.')
                : (hi ? 'कृपया कुछ देर बाद दोबारा कोशिश करें। कोई लोकल बिज़नेस डेटा नहीं दिखाया जाएगा।' : 'Please try again later. Local business data will not be shown.'),
                textAlign: TextAlign.center),
              const SizedBox(height: 18),
              FilledButton.icon(onPressed: () => setState(() { _load = _loadCloud(); }),
                icon: const Icon(Icons.refresh), label: Text(hi ? 'दोबारा कोशिश करें' : 'Retry')),
            ]),
          )),
        );
      }
      return CloudAccessGuard(
        controller: widget.controller,
        data: widget.data,
        builder: (context, onLogout) => DeviceLockGate(
          child: HomeShell(
            controller: widget.controller,
            data: widget.data,
            onLogout: onLogout,
          ),
        ),
      );
    },
  );
}


/// Periodically validates the Cloud session. Business screens are hidden as soon
/// as the session cannot be verified; cached in-memory data is never shown offline.
class CloudAccessGuard extends StatefulWidget {
  const CloudAccessGuard({super.key, required this.controller, required this.data, required this.builder});
  final AppController controller;
  final AppData data;
  final Widget Function(BuildContext context, Future<void> Function() onLogout) builder;

  @override
  State<CloudAccessGuard> createState() => _CloudAccessGuardState();
}

class _CloudAccessGuardState extends State<CloudAccessGuard> with WidgetsBindingObserver {
  AuthSessionStatus _status = AuthSessionStatus.authenticated;
  Timer? _timer;
  bool _checking = false;
  bool _reloading = false;
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _checkCloud());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkCloud();
  }

  Future<void> _logout() async {
    if (_loggingOut) return;
    _loggingOut = true;
    // Stop collecting GPS before revoking this device's Cloud session.
    try {
      await WalkGpsTracker.instance.stop();
    } catch (error) {
      debugPrint('GPS stop during logout: $error');
    }
    try {
      await AuthService.instance.logout();
    } finally {
      if (mounted) setState(() => _status = AuthSessionStatus.unauthenticated);
      _loggingOut = false;
    }
  }

  Future<void> _checkCloud() async {
    if (_checking || _loggingOut || !mounted ||
        _status == AuthSessionStatus.expired ||
        _status == AuthSessionStatus.unauthenticated ||
        _status == AuthSessionStatus.replaced) return;
    _checking = true;
    try {
      final previous = _status;
      final next = await AuthService.instance.checkSession();
      if (!mounted) return;
      if (next == AuthSessionStatus.authenticated &&
          previous != AuthSessionStatus.authenticated) {
        // Do not reveal business screens using stale in-memory data after an
        // outage. Reload the complete Cloud snapshot before restoring access.
        await _afterLogin();
        return;
      }
      if (next == AuthSessionStatus.replaced) {
        // Hide every business screen immediately before awaiting GPS shutdown.
        if (_status != next) setState(() => _status = next);
        try { await WalkGpsTracker.instance.stop(); } catch (_) {}
        return;
      }
      if (_status != next) setState(() => _status = next);
    } finally {
      _checking = false;
    }
  }

  Future<void> _afterLogin() async {
    if (_reloading) return;
    setState(() => _reloading = true);
    try {
      await AppRepository.instance.loadCloudOnly(widget.data);
      if (widget.data.activeWalk != null) {
        await WalkGpsTracker.instance.start(widget.data, requestPermission: false);
      }
      if (mounted) setState(() => _status = AuthSessionStatus.authenticated);
    } catch (_) {
      if (mounted) {
        final online = await AuthService.hasInternetAccess();
        if (mounted) {
          setState(() => _status = online ? AuthSessionStatus.unavailable : AuthSessionStatus.noInternet);
        }
      }
    } finally {
      if (mounted) setState(() => _reloading = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_status == AuthSessionStatus.authenticated) {
      return widget.builder(context, _logout);
    }
    if (_status == AuthSessionStatus.replaced) {
      return SessionReplacedGate(
        onAcknowledged: () async {
          await AuthService.instance.clearLocalSession();
          if (mounted) setState(() => _status = AuthSessionStatus.unauthenticated);
        },
      );
    }
    if (_status == AuthSessionStatus.unauthenticated || _status == AuthSessionStatus.expired) {
      final expired = _status == AuthSessionStatus.expired;
      final hi = Localizations.localeOf(context).languageCode == 'hi';
      return LoginPage(
        onSuccess: _afterLogin,
        notice: expired
          ? (hi ? 'आपका Login Session समाप्त हो गया। कृपया दोबारा Login करें।' : 'Your login session has expired. Please sign in again.')
          : null,
      );
    }
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final offline = _status == AuthSessionStatus.noInternet;
    return Scaffold(
      appBar: AppBar(title: const Text('DOJO WALK')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_rounded, size: 58, color: Color(0xFF475569)),
            const SizedBox(height: 18),
            Text(
              offline
                ? (hi ? 'इंटरनेट कनेक्शन नहीं है' : 'No internet connection')
                : (hi ? 'DOJO WALK Cloud Server से कनेक्शन नहीं हो पाया' : 'Could not connect to DOJO WALK Cloud Server'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Text(
              offline
                ? (hi ? 'इंटरनेट चालू करके Retry करें। सुरक्षा के लिए बिज़नेस डेटा छिपा दिया गया है।' : 'Turn on internet and retry. Business data is hidden for your security.')
                : (hi ? 'इंटरनेट चालू है, लेकिन Cloud Server उपलब्ध नहीं है। बिज़नेस डेटा छिपा दिया गया है।' : 'Internet is available, but Cloud Server is unavailable. Business data is hidden.'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _reloading ? null : _checkCloud,
              icon: _reloading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh),
              label: Text(_reloading ? (hi ? 'जाँच हो रही है…' : 'Checking…') : (hi ? 'दोबारा कोशिश करें' : 'Retry')),
            ),
          ]),
        ),
      ),
    );
  }
}

class DeviceLockGate extends StatefulWidget {
  const DeviceLockGate({super.key, required this.child});
  final Widget child;
  @override
  State<DeviceLockGate> createState() => _DeviceLockGateState();
}

class _DeviceLockGateState extends State<DeviceLockGate> with WidgetsBindingObserver {
  final LocalAuthentication _auth = LocalAuthentication();
  bool _ready = false;
  bool _enabled = false;
  bool _locked = false;
  bool _authenticating = false;
  bool _deviceSupported = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DeviceLockService.enabled.addListener(_onSettingChanged);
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
      _locked = enabled;
      _deviceSupported = supported;
      _ready = true;
    });
    if (enabled) await _authenticate();
  }

  void _onSettingChanged() {
    final enabled = DeviceLockService.enabled.value;
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      if (!enabled) _locked = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_enabled) return;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      if (mounted) setState(() => _locked = true);
    } else if (state == AppLifecycleState.resumed && _locked) {
      _authenticate();
    }
  }

  Future<void> _authenticate() async {
    if (!_enabled || _authenticating) return;
    _authenticating = true;
    try {
      final success = await _auth.authenticate(
        localizedReason: 'Unlock DOJO WALK to view your Cloud business data',
        options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
      );
      if (mounted && success) setState(() => _locked = false);
    } catch (_) {
      // Keep the Cloud data behind the lock and let the user retry.
    } finally {
      _authenticating = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _disableUnavailableLock() async {
    await DeviceLockService.setEnabled(false);
  }

  @override
  void dispose() {
    DeviceLockService.enabled.removeListener(_onSettingChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const DojoLoadingScreen();
    if (!_enabled || !_locked) return widget.child;
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(
      body: Center(child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.lock, size: 64, color: Color(0xFF475569)),
          const SizedBox(height: 18),
          Text(hi ? 'DOJO WALK लॉक है' : 'DOJO WALK is locked',
            style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(hi ? 'Cloud डेटा देखने के लिए फ़ोन PIN, Pattern या Biometrics से अनलॉक करें।'
            : 'Unlock with your phone PIN, pattern, fingerprint or face to view Cloud data.',
            textAlign: TextAlign.center),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _authenticating ? null : _authenticate,
            icon: const Icon(Icons.fingerprint),
            label: Text(_authenticating ? (hi ? 'जाँच हो रही है…' : 'Checking…') : (hi ? 'अनलॉक करें' : 'Unlock')),
          ),
          if (!_deviceSupported) ...[
            const SizedBox(height: 12),
            TextButton(
              onPressed: _disableUnavailableLock,
              child: Text(hi ? 'डिवाइस लॉक उपलब्ध नहीं — App Lock बंद करें' : 'Device lock unavailable — disable App Lock'),
            ),
          ],
        ]),
      )),
    );
  }
}

class SessionReplacedGate extends StatefulWidget {
  const SessionReplacedGate({super.key, required this.onAcknowledged});
  final Future<void> Function() onAcknowledged;

  @override
  State<SessionReplacedGate> createState() => _SessionReplacedGateState();
}

class _SessionReplacedGateState extends State<SessionReplacedGate> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showNotice());
  }

  Future<void> _showNotice() async {
    if (_shown || !mounted) return;
    _shown = true;
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(hi ? 'दूसरे फोन पर Login हुआ' : 'Account opened on another device'),
        content: Text(hi
          ? 'आपका DOJO WALK अकाउंट दूसरे फोन पर Login हुआ है। सुरक्षा के लिए इस फोन से एक्सेस बंद कर दिया गया है।'
          : 'Your DOJO WALK account was signed in on another phone. Access on this device has been closed for your security.'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (mounted) await widget.onAcknowledged();
  }

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: const DojoLoadingContent(),
  );
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.controller, required this.data});
  final AppController controller;
  final AppData data;
  @override
  State<AuthGate> createState() => _AuthGateState();
}
class _AuthGateState extends State<AuthGate> {
  late Future<AuthSessionStatus> _session;
  @override
  void initState() {
    super.initState();
    _session = AuthService.instance.checkSession();
  }
  void _signedIn() => setState(() { _session = Future.value(AuthSessionStatus.authenticated); });
  void _retrySession() => setState(() { _session = AuthService.instance.checkSession(); });
  @override
  Widget build(BuildContext context) {
    if (!AuthService.instance.isConfigured) {
      return Scaffold(
        appBar: AppBar(title: const Text('DOJO WALK')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(Icons.cloud_off, size: 52),
                SizedBox(height: 16),
                Text(
                  'Cloud Server configured नहीं है। सुरक्षित Cloud access के बिना business data नहीं खोला जा सकता।',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }
    return FutureBuilder<AuthSessionStatus>(
      future: _session,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const DojoLoadingScreen();
        }
        if (snapshot.data == AuthSessionStatus.authenticated) {
          return CloudBootstrap(controller: widget.controller, data: widget.data);
        }
        if (snapshot.data == AuthSessionStatus.replaced) {
          return SessionReplacedGate(
            onAcknowledged: () async {
              await AuthService.instance.clearLocalSession();
              if (mounted) setState(() { _session = Future.value(AuthSessionStatus.unauthenticated); });
            },
          );
        }
        if (snapshot.data == AuthSessionStatus.noInternet || snapshot.data == AuthSessionStatus.unavailable) {
          final offline = snapshot.data == AuthSessionStatus.noInternet;
          final hi = Localizations.localeOf(context).languageCode == 'hi';
          return Scaffold(
            appBar: AppBar(title: const Text('DOJO WALK')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_rounded, size: 58, color: Color(0xFF475569)),
                    const SizedBox(height: 18),
                    Text(
                      offline
                        ? (hi ? 'इंटरनेट कनेक्शन नहीं है' : 'No internet connection')
                        : (hi ? 'DOJO WALK Cloud Server से कनेक्शन नहीं हो पाया' : 'Could not connect to DOJO WALK Cloud Server'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      offline
                        ? (hi ? 'कृपया इंटरनेट चालू करके दोबारा कोशिश करें। आपका Login सुरक्षित है।' : 'Turn on internet and retry. Your login is still active.')
                        : (hi ? 'इंटरनेट चालू है, लेकिन Cloud Server उपलब्ध नहीं है। कुछ देर बाद कोशिश करें। आपका Login सुरक्षित है।' : 'Internet is available, but Cloud Server is unavailable. Please retry later. Your login is still active.'),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _retrySession,
                      icon: const Icon(Icons.refresh),
                      label: Text(hi ? 'दोबारा कोशिश करें' : 'Try again'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        if (snapshot.data == AuthSessionStatus.expired) {
          final hi = Localizations.localeOf(context).languageCode == 'hi';
          return LoginPage(
            onSuccess: _signedIn,
            notice: hi ? 'आपका Login Session समाप्त हो गया। कृपया दोबारा Login करें।' : 'Your login session has expired. Please sign in again.',
          );
        }
        return LoginPage(onSuccess: _signedIn);
      },
    );
  }
}