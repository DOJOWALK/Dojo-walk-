import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';
import '../data/app_data.dart';
import '../utils/time_format.dart';

class WalkDetailsPage extends StatelessWidget {
  const WalkDetailsPage({super.key, required this.walk});
  final WalkRecord walk;

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final started = walk.startedAt.toLocal();
    final finished = walk.finishedAt?.toLocal();
    final date = '${started.day.toString().padLeft(2, '0')}/${started.month.toString().padLeft(2, '0')}/${started.year}';
    final time = '${formatClock(started)} – ${finished == null ? '-' : formatClock(finished)}';
    return Scaffold(
      appBar: AppBar(
        title: Text(hi ? 'वॉक विवरण' : 'Walk details'),
        actions: [IconButton(
          tooltip: hi ? 'रिपोर्ट शेयर करें' : 'Share report',
          icon: const Icon(Icons.share_outlined),
          onPressed: () => _shareReport(context, hi),
        )],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const CircleAvatar(backgroundColor: Color(0x1FF47B20), child: Icon(Icons.pets, color: Color(0xFFF47B20))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(walk.petName, style: Theme.of(context).textTheme.titleLarge),
              Text(walk.customerName),
            ])),
            const Icon(Icons.check_circle, color: Colors.green),
          ]),
          const Divider(height: 26),
          _line(hi ? 'तारीख' : 'Date', date),
          _line(hi ? 'समय' : 'Time', time),
          _line(hi ? 'अवधि' : 'Duration', '${walk.durationSeconds ~/ 3600}h ${(walk.durationSeconds ~/ 60) % 60}m'),
          _line(hi ? 'दूरी' : 'Distance', '${walk.distanceMeters.toStringAsFixed(0)} m'),
          _line(hi ? 'GPS पॉइंट' : 'GPS points', '${walk.route.length}'),
          _line(hi ? 'Walk ID' : 'Walk ID', walk.id),
        ]))),
        Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text(hi ? 'रिकॉर्ड किया गया रूट' : 'Recorded route', style: Theme.of(context).textTheme.titleLarge)),
        Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(children: [
          if (walk.route.length >= 2)
            SizedBox(
              height: 280,
              width: double.infinity,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _WalkRouteMap(points: walk.route),
              ),
            ),
          if (walk.route.length < 2)
            SizedBox(height: 150, child: Center(child: Text(
              hi ? 'मैप दिखाने के लिए पर्याप्त GPS पॉइंट नहीं हैं' : 'Not enough GPS points to show the map'))),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.trip_origin, size: 14, color: Colors.green),
            const SizedBox(width: 5),
            Text(hi ? 'शुरुआत' : 'Start'),
            const SizedBox(width: 18),
            const Icon(Icons.location_on, size: 14, color: Colors.red),
            const SizedBox(width: 5),
            Text(hi ? 'अंत' : 'Finish'),
          ]),
          if (walk.route.isNotEmpty) ...[
            const Divider(height: 22),
            Align(alignment: Alignment.centerLeft, child: Text(
              (hi ? 'पहला GPS: ' : 'First GPS: ') +
              '${walk.route.first['lat']!.toStringAsFixed(5)}, ${walk.route.first['lon']!.toStringAsFixed(5)}',
              style: const TextStyle(fontSize: 12))),
            Align(alignment: Alignment.centerLeft, child: Text(
              (hi ? 'आखिरी GPS: ' : 'Last GPS: ') +
              '${walk.route.last['lat']!.toStringAsFixed(5)}, ${walk.route.last['lon']!.toStringAsFixed(5)}',
              style: const TextStyle(fontSize: 12))),
          ],
        ]))),
        Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text(hi ? 'वॉक नोट्स' : 'Walk notes', style: Theme.of(context).textTheme.titleLarge)),
        Card(child: Padding(padding: const EdgeInsets.all(16),
          child: Text(walk.notes.isEmpty ? (hi ? 'कोई नोट नहीं जोड़ा गया।' : 'No notes were added.') : walk.notes))),
      ]),
    );
  }

  Future<void> _shareReport(BuildContext context, bool hi) async {
    final started = walk.startedAt.toLocal();
    final finished = walk.finishedAt?.toLocal();
    final date = '${started.day.toString().padLeft(2, '0')}/${started.month.toString().padLeft(2, '0')}/${started.year}';
    final duration = '${walk.durationSeconds ~/ 60} min';
    final distance = '${walk.distanceMeters.toStringAsFixed(0)} m';
    String mapLink(Map<String, double> point) =>
        'https://www.openstreetmap.org/?mlat=\${point['lat']}&mlon=\${point['lon']}#map=17/\${point['lat']}/\${point['lon']}';
    final startLink = walk.route.isNotEmpty ? mapLink(walk.route.first) : '';
    final finishLink = walk.route.isNotEmpty ? mapLink(walk.route.last) : '';
    final report = hi
      ? '🐾✨ DOJO WALK – वॉक रिपोर्ट ✨🐾\n'
        '🐶 पेट: \${walk.petName}\n'
        '👤 ग्राहक: \${walk.customerName}\n'
        '📅 तारीख: $date\n'
        '🟢 शुरू: \${formatClock(started)}\n'
        '🔴 समाप्त: \${finished == null ? '-' : formatClock(finished)}\n'
        '⏱️ अवधि: $duration\n'
        '📏 दूरी: $distance\n'
        '📍 GPS पॉइंट: \${walk.route.length}\n'
        '📝 नोट्स: \${walk.notes.isEmpty ? '-' : walk.notes}'
        '\${startLink.isEmpty ? '' : '\n🚩 Start location: $startLink'}'
        '\${finishLink.isEmpty ? '' : '\n🏁 Finish location: $finishLink'}'
        '\n\nधन्यवाद! 💛\nDOJO WALK'
      : '🐾✨ DOJO WALK – WALK REPORT ✨🐾\n'
        '🐶 Pet: \${walk.petName}\n'
        '👤 Customer: \${walk.customerName}\n'
        '📅 Date: $date\n'
        '🟢 Started: \${formatClock(started)}\n'
        '🔴 Finished: \${finished == null ? '-' : formatClock(finished)}\n'
        '⏱️ Duration: $duration\n'
        '📏 Distance: $distance\n'
        '📍 GPS points: \${walk.route.length}\n'
        '📝 Notes: \${walk.notes.isEmpty ? '-' : walk.notes}'
        '\${startLink.isEmpty ? '' : '\n🚩 Start location: $startLink'}'
        '\${finishLink.isEmpty ? '' : '\n🏁 Finish location: $finishLink'}'
        '\n\nThank you! 💛\nDOJO WALK';
    await Share.share(report, subject: hi ? 'वॉक रिपोर्ट' : 'Walk report');
  }

  Widget _line(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(children: [
      Expanded(child: Text(label, style: const TextStyle(color: Colors.grey))),
      Flexible(child: Text(value, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600))),
    ]),
  );
}

class _WalkRouteMap extends StatelessWidget {
  const _WalkRouteMap({required this.points});
  final List<Map<String, double>> points;

  @override
  Widget build(BuildContext context) {
    final locations = points
        .map((p) => LatLng(p['lat']!, p['lon']!))
        .toList(growable: false);
    final center = LatLng(
      locations.map((p) => p.latitude).reduce((a, b) => a + b) / locations.length,
      locations.map((p) => p.longitude).reduce((a, b) => a + b) / locations.length,
    );
    return FlutterMap(
      options: MapOptions(initialCenter: center, initialZoom: 16),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.dojowalk.walk_manager_pro',
        ),
        PolylineLayer(polylines: [
          Polyline(points: locations, color: const Color(0xFFF47B20), strokeWidth: 5),
        ]),
        MarkerLayer(markers: [
          Marker(
            point: locations.first,
            width: 42,
            height: 42,
            child: const Icon(Icons.trip_origin, color: Colors.green, size: 30),
          ),
          Marker(
            point: locations.last,
            width: 42,
            height: 42,
            child: const Icon(Icons.location_on, color: Colors.red, size: 36),
          ),
        ]),
        const RichAttributionWidget(
          attributions: [TextSourceAttribution('© OpenStreetMap contributors')],
        ),
      ],
    );
  }
}
