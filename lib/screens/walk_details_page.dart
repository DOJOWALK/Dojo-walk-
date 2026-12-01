import 'dart:convert';
import 'dart:typed_data';
import 'package:cross_file/cross_file.dart';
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
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          Positioned.fill(
            child: walk.route.length >= 2
                ? _WalkRouteMap(points: walk.route)
                : Container(
                    color: const Color(0xFFE8E8E8),
                    child: Center(
                      child: Text(hi
                          ? 'मैप दिखाने के लिए पर्याप्त GPS पॉइंट नहीं हैं'
                          : 'Not enough GPS points to show the map'),
                    ),
                  ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Row(
                  children: [
                    Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      elevation: 3,
                      child: IconButton(
                        tooltip: hi ? 'वापस' : 'Back',
                        icon: const Icon(Icons.arrow_back),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
                        ),
                        child: Text(
                          hi ? 'वॉक का पूरा रूट' : 'Full walk route',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      elevation: 3,
                      child: IconButton(
                        tooltip: hi ? 'रिपोर्ट शेयर करें' : 'Share report',
                        icon: const Icon(Icons.share_outlined),
                        onPressed: () => _shareReport(context, hi),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: 0.32,
            minChildSize: 0.19,
            maxChildSize: 0.88,
            snap: true,
            snapSizes: const [0.32, 0.62, 0.88],
            builder: (context, scrollController) {
              return Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 14, offset: Offset(0, -3))],
                ),
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 30),
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 5,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade400,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(children: [
                      const CircleAvatar(
                        backgroundColor: Color(0x1FF47B20),
                        child: Icon(Icons.pets, color: Color(0xFFF47B20)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(walk.petName, style: Theme.of(context).textTheme.titleLarge),
                          Text(walk.customerName, style: const TextStyle(color: Colors.grey)),
                        ],
                      )),
                      const Icon(Icons.check_circle, color: Colors.green),
                    ]),
                    const Divider(height: 26),
                    Text(hi ? 'वॉक की जानकारी' : 'Walk information',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    _line(hi ? 'तारीख' : 'Date', date),
                    _line(hi ? 'समय' : 'Time', time),
                    _line(hi ? 'अवधि' : 'Duration', '${walk.durationSeconds ~/ 3600}h ${(walk.durationSeconds ~/ 60) % 60}m'),
                    _line(hi ? 'दूरी' : 'Distance', '${walk.distanceMeters.toStringAsFixed(0)} m'),
                    _line(hi ? 'GPS पॉइंट' : 'GPS points', '${walk.route.length}'),
                    _line(hi ? 'Walk ID' : 'Walk ID', walk.id),
                    const Divider(height: 26),
                    Text(hi ? 'रिकॉर्ड किया गया रूट' : 'Recorded route',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    _line(hi ? 'शुरुआती GPS' : 'Start GPS', walk.route.isEmpty
                        ? '-' : '${walk.route.first['lat']!.toStringAsFixed(5)}, ${walk.route.first['lon']!.toStringAsFixed(5)}'),
                    _line(hi ? 'आखिरी GPS' : 'Finish GPS', walk.route.isEmpty
                        ? '-' : '${walk.route.last['lat']!.toStringAsFixed(5)}, ${walk.route.last['lon']!.toStringAsFixed(5)}'),
                    const Divider(height: 26),
                    Text(hi ? 'वॉक नोट्स' : 'Walk notes',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Text(walk.notes.isEmpty
                        ? (hi ? 'कोई नोट नहीं जोड़ा गया।' : 'No notes were added.')
                        : walk.notes),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _shareReport(context, hi),
                        icon: const Icon(Icons.share_outlined),
                        label: Text(hi ? 'वॉक रिपोर्ट शेयर करें' : 'Share walk report'),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _shareReport(BuildContext context, bool hi) async {
    final started = walk.startedAt.toLocal();
    final finished = walk.finishedAt?.toLocal();
    final date = '${started.day.toString().padLeft(2, '0')}/${started.month.toString().padLeft(2, '0')}/${started.year}';
    final duration = '${walk.durationSeconds ~/ 60} min';
    final distance = '${walk.distanceMeters.toStringAsFixed(0)} m';
    String mapLink(Map<String, double> point) =>
        'https://www.openstreetmap.org/?mlat=${point['lat']}&mlon=${point['lon']}#map=17/${point['lat']}/${point['lon']}';
    final startLink = walk.route.isNotEmpty ? mapLink(walk.route.first) : '';
    final finishLink = walk.route.isNotEmpty ? mapLink(walk.route.last) : '';
    final report = hi
      ? '🐾✨ DOJO WALK – वॉक रिपोर्ट ✨🐾\n'
        '🐶 पेट: ${walk.petName}\n'
        '👤 ग्राहक: ${walk.customerName}\n'
        '📅 तारीख: $date\n'
        '🟢 शुरू: ${formatClock(started)}\n'
        '🔴 समाप्त: ${finished == null ? '-' : formatClock(finished)}\n'
        '⏱️ अवधि: $duration\n'
        '📏 दूरी: $distance\n'
        '📍 GPS पॉइंट: ${walk.route.length}\n'
        '📝 नोट्स: ${walk.notes.isEmpty ? '-' : walk.notes}'
        '${startLink.isEmpty ? '' : '\n🚩 Start location: $startLink'}'
        '${finishLink.isEmpty ? '' : '\n🏁 Finish location: $finishLink'}'
        '\n\nधन्यवाद! 💛\nDOJO WALK'
      : '🐾✨ DOJO WALK – WALK REPORT ✨🐾\n'
        '🐶 Pet: ${walk.petName}\n'
        '👤 Customer: ${walk.customerName}\n'
        '📅 Date: $date\n'
        '🟢 Started: ${formatClock(started)}\n'
        '🔴 Finished: ${finished == null ? '-' : formatClock(finished)}\n'
        '⏱️ Duration: $duration\n'
        '📏 Distance: $distance\n'
        '📍 GPS points: ${walk.route.length}\n'
        '📝 Notes: ${walk.notes.isEmpty ? '-' : walk.notes}'
        '${startLink.isEmpty ? '' : '\n🚩 Start location: $startLink'}'
        '${finishLink.isEmpty ? '' : '\n🏁 Finish location: $finishLink'}'
        '\n\nThank you! 💛\nDOJO WALK';
    if (walk.route.length >= 2) {
      final gpx = _buildGpx();
      final safeId = walk.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '-');
      await Share.shareXFiles(
        [
          XFile.fromData(
            Uint8List.fromList(utf8.encode(gpx)),
            mimeType: 'application/gpx+xml',
            name: 'DOJO-WALK-$safeId.gpx',
          ),
        ],
        text: report,
        subject: hi ? 'वॉक रिपोर्ट और पूरा GPS रूट' : 'Walk report and full GPS route',
      );
    } else {
      await Share.share(report, subject: hi ? 'वॉक रिपोर्ट' : 'Walk report');
    }
  }


  String _buildGpx() {
    String xml(String value) => value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
    final points = walk.route.map((point) {
      final lat = point['lat']!.toStringAsFixed(7);
      final lon = point['lon']!.toStringAsFixed(7);
      return '    <trkpt lat="$lat" lon="$lon"></trkpt>';
    }).join('\n');
    return '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<gpx version="1.1" creator="DOJO WALK" '
        'xmlns="http://www.topografix.com/GPX/1/1">\n'
        '  <metadata><name>${xml(walk.petName)} - DOJO WALK</name></metadata>\n'
        '  <trk><name>${xml(walk.petName)} walk</name><trkseg>\n'
        '$points\n'
        '  </trkseg></trk>\n'
        '</gpx>';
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
    final bounds = LatLngBounds.fromPoints(locations);
    final hasRouteExtent = locations.any((point) =>
        (point.latitude - locations.first.latitude).abs() > 0.00001 ||
        (point.longitude - locations.first.longitude).abs() > 0.00001);
    return FlutterMap(
      options: hasRouteExtent
          ? MapOptions(
              initialCenter: center,
              initialZoom: 16,
              initialCameraFit: CameraFit.bounds(
                bounds: bounds,
                padding: const EdgeInsets.all(36),
              ),
            )
          : MapOptions(initialCenter: center, initialZoom: 16),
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
