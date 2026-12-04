import 'app_data.dart';

/// Shared walk-history filtering and aggregation used by reports and profiles.
abstract final class WalkAnalyticsEngine {
  /// Preserves the app's existing definition of a reportable completed walk.
  static bool isReportableCompleted(WalkRecord walk) =>
      walk.finishedAt != null &&
      !walk.customerUnavailable &&
      walk.status != 'missed';

  static List<WalkRecord> completedWalks(Iterable<WalkRecord> walks) =>
      walks.where(isReportableCompleted).toList();

  static List<WalkRecord> customerCompletedWalks(
    Iterable<WalkRecord> walks, {
    required String customerId,
    DateTime? startInclusive,
    DateTime? endExclusive,
    bool ascending = false,
  }) {
    final result = completedWalks(walks.where((walk) {
      if (walk.customerId != customerId) return false;
      if (startInclusive != null && walk.startedAt.isBefore(startInclusive)) {
        return false;
      }
      if (endExclusive != null && !walk.startedAt.isBefore(endExclusive)) {
        return false;
      }
      return true;
    }));
    result.sort((a, b) => ascending
        ? a.startedAt.compareTo(b.startedAt)
        : b.startedAt.compareTo(a.startedAt));
    return result;
  }

  static WalkAnalyticsSummary summarize(Iterable<WalkRecord> walks) {
    final records = completedWalks(walks);
    return WalkAnalyticsSummary(
      completedWalks: records.length,
      totalDurationSeconds: records.fold<int>(
        0, (sum, walk) => sum + walk.durationSeconds,
      ),
      totalDistanceMeters: records.fold<double>(
        0, (sum, walk) => sum + walk.distanceMeters,
      ),
      totalPeeCount: records.fold<int>(
        0, (sum, walk) => sum + walk.peeCount,
      ),
      totalPoopCount: records.fold<int>(
        0, (sum, walk) => sum + walk.poopCount,
      ),
    );
  }

  static int countOnDay(Iterable<WalkRecord> walks, DateTime day) =>
      completedWalks(walks).where((walk) =>
        walk.startedAt.year == day.year &&
        walk.startedAt.month == day.month &&
        walk.startedAt.day == day.day).length;

  static int countInMonth(Iterable<WalkRecord> walks, DateTime month) =>
      completedWalks(walks).where((walk) =>
        walk.startedAt.year == month.year &&
        walk.startedAt.month == month.month).length;
}

class WalkAnalyticsSummary {
  const WalkAnalyticsSummary({
    required this.completedWalks,
    required this.totalDurationSeconds,
    required this.totalDistanceMeters,
    required this.totalPeeCount,
    required this.totalPoopCount,
  });

  final int completedWalks;
  final int totalDurationSeconds;
  final double totalDistanceMeters;
  final int totalPeeCount;
  final int totalPoopCount;
}
