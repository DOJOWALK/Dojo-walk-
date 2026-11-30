import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../data/app_data.dart';

class WalkDetailsPage extends StatelessWidget {
  const WalkDetailsPage({super.key, required this.walk});
  final WalkRecord walk;

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final started = walk.startedAt.toLocal();
    final finished = walk.finishedAt?.toLocal();
    final date = '${started.day.toString().padLeft(2, '0')}/${started.month.toString().padLeft(2, '0')}/${started.year}';
    final time = '${_clock(started)} – ${finished == null ? '-' : _clock(finished)}';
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
            SizedBox(height: 220, width: double.infinity,
              child: CustomPaint(painter: _RoutePainter(walk.route))),
          if (walk.route.length < 2)
            SizedBox(height: 150, child: Center(child: Text(
              hi ? 'रूट दिखाने के लिए पर्याप्त GPS पॉइंट नहीं हैं' : 'Not enough GPS points to draw a route'))),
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
    final routeLink = walk.route.isNotEmpty
        ? 'https://www.openstreetmap.org/?mlat=${walk.route.last['lat']}&mlon=${walk.route.last['lon']}#map=16/${walk.route.last['lat']}/${walk.route.last['lon']}'
        : '';
    final report = hi
      ? '🐾 वॉक रिपोर्ट\\nपेट: ${walk.petName}\\nग्राहक: ${walk.customerName}\\nतारीख: $date\\nशुरू: ${_clock(started)}\\nसमाप्त: ${finished == null ? '-' : _clock(finished)}\\nअवधि: $duration\\nदूरी: $distance\\nGPS पॉइंट: ${walk.route.length}\\nनोट्स: ${walk.notes.isEmpty ? '-' : walk.notes}${routeLink.isEmpty ? '' : '\\nअंतिम लोकेशन: $routeLink'}\\n\\nWalk Manager Pro'
      : '🐾 Walk report\\nPet: ${walk.petName}\\nCustomer: ${walk.customerName}\\nDate: $date\\nStarted: ${_clock(started)}\\nFinished: ${finished == null ? '-' : _clock(finished)}\\nDuration: $duration\\nDistance: $distance\\nGPS points: ${walk.route.length}\\nNotes: ${walk.notes.isEmpty ? '-' : walk.notes}${routeLink.isEmpty ? '' : '\\nLast location: $routeLink'}\\n\\nWalk Manager Pro';
    await Share.share(report, subject: hi ? 'वॉक रिपोर्ट' : 'Walk report');
  }

  String _clock(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Widget _line(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(children: [
      Expanded(child: Text(label, style: const TextStyle(color: Colors.grey))),
      Flexible(child: Text(value, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600))),
    ]),
  );
}

class _RoutePainter extends CustomPainter {
  const _RoutePainter(this.points);
  final List<Map<String, double>> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final lats = points.map((p) => p['lat']!).toList();
    final lons = points.map((p) => p['lon']!).toList();
    final minLat = lats.reduce((a, b) => a < b ? a : b);
    final maxLat = lats.reduce((a, b) => a > b ? a : b);
    final minLon = lons.reduce((a, b) => a < b ? a : b);
    final maxLon = lons.reduce((a, b) => a > b ? a : b);
    final latSpan = (maxLat - minLat).abs();
    final lonSpan = (maxLon - minLon).abs();
    final scale = (size.width - 36) / (lonSpan > latSpan ? (lonSpan == 0 ? 1 : lonSpan) : (latSpan == 0 ? 1 : latSpan));
    final usableW = lonSpan * scale;
    final usableH = latSpan * scale;
    final left = (size.width - usableW) / 2;
    final top = (size.height - usableH) / 2;
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = left + (lons[i] - minLon) * scale;
      final y = size.height - top - (lats[i] - minLat) * scale;
      if (i == 0) { path.moveTo(x, y); } else { path.lineTo(x, y); }
    }
    final paint = Paint()..color = const Color(0xFFF47B20)..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint);
    final start = Offset(left + (lons.first - minLon) * scale, size.height - top - (lats.first - minLat) * scale);
    final end = Offset(left + (lons.last - minLon) * scale, size.height - top - (lats.last - minLat) * scale);
    canvas.drawCircle(start, 7, Paint()..color = Colors.green);
    canvas.drawCircle(end, 7, Paint()..color = Colors.red);
  }

  @override
  bool shouldRepaint(covariant _RoutePainter oldDelegate) => oldDelegate.points != points;
}
