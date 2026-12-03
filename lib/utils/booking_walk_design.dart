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
