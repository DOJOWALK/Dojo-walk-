import 'package:flutter/material.dart';

/// Shared visual tokens for every Booking- and Walk-related screen.
abstract final class BookingWalkDesign {
  static const Color primary = Color(0xFFF47B20);
  static const Color secondary = Color(0xFF475569);
  static const Color page = Color(0xFFF5F6F8);
  static const Color softPrimary = Color(0xFFFFF0E2);
  static const Color border = Color(0xFFE2E8F0);
  static const Color success = Color(0xFF16A34A);
  static const Color danger = Color(0xFFDC2626);

  static const double pageHorizontal = 16;
  static const double pageTop = 14;
  static const double pageBottom = 24;
  static const double sectionGap = 14;
  static const double itemGap = 10;
  static const double cardRadius = 18;
  static const double controlRadius = 14;

  static const EdgeInsets pagePadding = EdgeInsets.fromLTRB(
    pageHorizontal, pageTop, pageHorizontal, pageBottom,
  );

  static BorderRadius get cardBorderRadius =>
      BorderRadius.circular(cardRadius);
}


/// Clear three-step lifecycle shown on scheduled, live and completed walk screens.
class WalkProgressFlow extends StatelessWidget {
  const WalkProgressFlow({super.key, required this.stage, this.hi = false, this.exceptionStatus});
  /// 0 = Scheduled, 1 = Live, 2 = Completed.
  final int stage;
  final bool hi;
  final String? exceptionStatus;

  @override
  Widget build(BuildContext context) {
    if (exceptionStatus != null) {
      final missed = exceptionStatus == 'missed';
      final rescheduled = exceptionStatus == 'rescheduled';
      final color = missed ? BookingWalkDesign.danger : BookingWalkDesign.secondary;
      final label = missed
          ? (hi ? 'वॉक मिस्ड' : 'Walk Missed')
          : rescheduled
              ? (hi ? 'वॉक रीशेड्यूल हुई' : 'Walk Rescheduled')
              : (hi ? 'ग्राहक उपलब्ध नहीं' : 'Customer Unavailable');
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: color.withOpacity(.09),
          borderRadius: BorderRadius.circular(BookingWalkDesign.controlRadius),
          border: Border.all(color: color.withOpacity(.25)),
        ),
        child: Row(children: [
          Icon(missed ? Icons.event_busy : rescheduled ? Icons.event_repeat : Icons.info_outline, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800))),
        ]),
      );
    }

    final labels = hi ? ['शेड्यूल', 'वॉक चालू', 'पूरी हुई'] : ['Scheduled', 'Live Walk', 'Completed'];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(BookingWalkDesign.cardRadius),
        border: Border.all(color: BookingWalkDesign.border),
      ),
      child: Row(children: List.generate(3, (index) {
        final done = index < stage;
        final current = index == stage;
        final color = done || current ? BookingWalkDesign.success : BookingWalkDesign.border;
        return Expanded(child: Row(children: [
          Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 28, height: 28,
              decoration: BoxDecoration(
                color: done || current ? color : BookingWalkDesign.page,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(done ? Icons.check : index == 0 ? Icons.event : index == 1 ? Icons.directions_walk : Icons.flag,
                size: 15, color: done || current ? Colors.white : BookingWalkDesign.secondary),
            ),
            const SizedBox(height: 5),
            Text(labels[index], textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10, fontWeight: current ? FontWeight.w800 : FontWeight.w600,
                color: current ? BookingWalkDesign.success : Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
          if (index < 2)
            Expanded(child: Container(height: 2, margin: const EdgeInsets.only(left: 5, right: 5, bottom: 18),
              color: index < stage ? BookingWalkDesign.success : BookingWalkDesign.border)),
        ]));
      })),
    );
  }
}
