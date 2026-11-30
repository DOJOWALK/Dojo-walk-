import 'package:flutter/material.dart';

void main() => runApp(const WalkManagerProApp());

const brandOrange = Color(0xFFF47B20);

class WalkManagerProApp extends StatelessWidget {
  const WalkManagerProApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Walk Manager Pro',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: brandOrange),
        scaffoldBackgroundColor: const Color(0xFFF7F7F7),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Color(0xFF222222),
          elevation: 0,
        ),
      ),
      home: const MainShell(),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int selectedIndex = 0;

  static const pages = <Widget>[
    DashboardScreen(),
    CustomersScreen(),
    ScheduleScreen(),
    HistoryScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: brandOrange,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.pets, color: Colors.white),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Walk Manager Pro',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                Text('आपका वॉक मैनेजर',
                    style: TextStyle(fontSize: 11, color: Colors.grey)),
              ],
            ),
          ],
        ),
      ),
      body: pages[selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (value) =>
            setState(() => selectedIndex = value),
        indicatorColor: brandOrange.withValues(alpha: 0.14),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.dashboard_outlined), label: 'होम'),
          NavigationDestination(
              icon: Icon(Icons.people_outline), label: 'ग्राहक'),
          NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined), label: 'शेड्यूल'),
          NavigationDestination(icon: Icon(Icons.history), label: 'इतिहास'),
        ],
      ),
    );
  }
}

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [brandOrange, Color(0xFFFFA34D)]),
            borderRadius: BorderRadius.circular(22),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('नमस्ते! 👋',
                  style: TextStyle(color: Colors.white, fontSize: 16)),
              SizedBox(height: 5),
              Text('आज की वॉक तैयार हैं?',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold)),
              SizedBox(height: 12),
              Text('अपने ग्राहकों और वॉक को एक जगह मैनेज करें।',
                  style: TextStyle(color: Colors.white)),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Row(
          children: [
            Expanded(child: _StatCard(label: 'आज की वॉक', value: '0')),
            SizedBox(width: 12),
            Expanded(child: _StatCard(label: 'कुल ग्राहक', value: '0')),
          ],
        ),
        const SizedBox(height: 22),
        const Text('आज का शेड्यूल',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(22),
            child: Column(
              children: [
                Icon(Icons.event_available, size: 42, color: brandOrange),
                SizedBox(height: 10),
                Text('अभी कोई वॉक शेड्यूल नहीं है',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                SizedBox(height: 5),
                Text('ग्राहक जोड़ने के बाद उनकी वॉक यहाँ दिखाई देगी।',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.pets, color: brandOrange),
              const SizedBox(height: 10),
              Text(value,
                  style: const TextStyle(
                      fontSize: 26, fontWeight: FontWeight.bold)),
              Text(label, style: const TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      );
}

class CustomersScreen extends StatelessWidget {
  const CustomersScreen({super.key});

  @override
  Widget build(BuildContext context) => const _EmptyScreen(
        icon: Icons.people_alt_outlined,
        title: 'ग्राहक',
        description:
            'यहाँ ग्राहक का नाम, मोबाइल, पता, पेट डिटेल और सेवा शेड्यूल मैनेज होगा।',
      );
}

class ScheduleScreen extends StatelessWidget {
  const ScheduleScreen({super.key});

  @override
  Widget build(BuildContext context) => const _EmptyScreen(
        icon: Icons.calendar_month,
        title: 'वॉक शेड्यूल',
        description:
            'सुबह / शाम की recurring वॉक और सप्ताह के दिन यहाँ दिखेंगे।',
      );
}

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) => const _EmptyScreen(
        icon: Icons.history,
        title: 'वॉक इतिहास',
        description:
            'पूरी हुई वॉक, समय, दूरी, GPS रूट और WhatsApp रिपोर्ट यहाँ आएँगे।',
      );
}

class _EmptyScreen extends StatelessWidget {
  const _EmptyScreen({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 54, color: brandOrange),
              const SizedBox(height: 14),
              Text(title,
                  style: const TextStyle(
                      fontSize: 21, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(description,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      );
}
