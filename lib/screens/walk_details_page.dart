import 'dart:typed_data';
import 'dart:ui' as ui;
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
    final png = await _buildShareCard(hi);
    final safeId = walk.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '-');
    await Share.shareXFiles(
      [
        XFile.fromData(
          png,
          mimeType: 'image/png',
          name: 'DOJO-WALK-$safeId.png',
        ),
      ],
      text: hi ? '🐾 DOJO WALK – वॉक पूरी हुई! 💛' : '🐾 DOJO WALK – Walk completed! 💛',
      subject: hi ? 'DOJO WALK वॉक कार्ड' : 'DOJO WALK completion card',
    );
  }

  Future<Uint8List> _buildShareCard(bool hi) async {
    const width = 1080.0;
    const height = 1350.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, width, height));

    final background = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFF4E8), Color(0xFFFFE2C5), Color(0xFFFFF9F2)],
      ).createShader(const Rect.fromLTWH(0, 0, width, height));
    canvas.drawRect(const Rect.fromLTWH(0, 0, width, height), background);

    final card = RRect.fromRectAndRadius(
      const Rect.fromLTWH(54, 54, 972, 1242),
      const Radius.circular(48),
    );
    canvas.drawRRect(card, Paint()..color = Colors.white);
    canvas.drawRRect(
      card,
      Paint()
        ..color = const Color(0xFFF47B20)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );

    void drawText(String value, double x, double y, double maxWidth,
        {double size = 42, Color color = const Color(0xFF292929),
        FontWeight weight = FontWeight.w500, TextAlign align = TextAlign.left}) {
      final painter = TextPainter(
        text: TextSpan(
          text: value,
          style: TextStyle(fontSize: size, color: color, fontWeight: weight),
        ),
        textDirection: TextDirection.ltr,
        textAlign: align,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: maxWidth);
      painter.paint(canvas, Offset(x, y));
    }

    void drawStat(double x, double y, String label, String value) {
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, 430, 150),
        const Radius.circular(28),
      );
      canvas.drawRRect(rect, Paint()..color = const Color(0xFFFFF1E5));
      drawText(label, x + 28, y + 22, 374,
          size: 30, color: const Color(0xFF77716B));
      drawText(value, x + 28, y + 70, 374,
          size: 48, color: const Color(0xFF292929), weight: FontWeight.bold);
    }

    final started = walk.startedAt.toLocal();
    final finished = walk.finishedAt?.toLocal();
    final date = '${started.day.toString().padLeft(2, '0')}/${started.month.toString().padLeft(2, '0')}/${started.year}';
    final duration = '${walk.durationSeconds ~/ 60} min';
    final distance = walk.distanceMeters >= 1000
        ? '${(walk.distanceMeters / 1000).toStringAsFixed(2)} km'
        : '${walk.distanceMeters.toStringAsFixed(0)} m';

    drawText('🐾 DOJO WALK', 100, 112, 880,
        size: 72, color: const Color(0xFFF47B20), weight: FontWeight.bold);
    drawText(hi ? 'वॉक सफलतापूर्वक पूरी हुई!' : 'WALK COMPLETED!',
        104, 225, 870, size: 48, weight: FontWeight.bold);
    canvas.drawCircle(const Offset(540, 430), 112,
        Paint()..color = const Color(0xFFFFE7D2));
    drawText('🐶', 440, 350, 200, size: 120, align: TextAlign.center);
    drawText(walk.petName, 120, 570, 840,
        size: 64, weight: FontWeight.bold, align: TextAlign.center);
    drawText(hi ? 'ग्राहक' : 'CUSTOMER', 120, 660, 840,
        size: 28, color: const Color(0xFF77716B), align: TextAlign.center);
    drawText(walk.customerName, 120, 705, 840,
        size: 42, weight: FontWeight.w600, align: TextAlign.center);

    drawStat(110, 810, hi ? 'तारीख' : 'DATE', date);
    drawStat(540, 810, hi ? 'समय' : 'TIME',
        '${formatClock(started)} – ${finished == null ? '-' : formatClock(finished)}');
    drawStat(110, 990, hi ? 'वॉक की अवधि' : 'DURATION', duration);
    drawStat(540, 990, hi ? 'कुल दूरी' : 'DISTANCE', distance);

    drawText(
      hi
          ? '🐾 Pee: ${walk.peeCount}     💩 Poop: ${walk.poopCount}'
          : '🐾 Pee: ${walk.peeCount}     💩 Poop: ${walk.poopCount}',
      120, 1180, 840, size: 34, color: const Color(0xFF5F5147),
      weight: FontWeight.w600, align: TextAlign.center,
    );
    drawText(hi ? 'आपका दिन अच्छा रहे! 💛' : 'Have a pawsome day! 💛',
        120, 1240, 840, size: 32, color: const Color(0xFFF47B20),
        weight: FontWeight.bold, align: TextAlign.center);

    final picture = recorder.endRecording();
    final image = await picture.toImage(width.toInt(), height.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    if (data == null) throw StateError('Could not create walk share card');
    return data.buffer.asUint8List();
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
