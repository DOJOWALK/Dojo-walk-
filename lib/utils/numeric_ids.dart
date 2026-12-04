import 'dart:math';

/// Numeric ID categories used across DOJO WALK records.
enum NumericIdCategory {
  booking(1),
  customer(2),
  pet(3),
  walk(4),
  makeupWalk(5),
  finance(6);

  const NumericIdCategory(this.digit);
  final int digit;
}

/// Generates a readable 10-digit numeric ID for a record category.
/// The first digit identifies the category; the remaining digits are numeric.
final Map<int, int> _lastIssuedNumericId = <int, int>{};

String nextNumericId(
  NumericIdCategory category,
  Iterable<String> existingIds,
) {
  final categoryDigit = category.digit;
  var highest = 0;
  for (final id in existingIds) {
    if (id.length != 10 || id.codeUnitAt(0) != 48 + categoryDigit) continue;
    final suffix = int.tryParse(id.substring(1));
    if (suffix != null && suffix > highest) highest = suffix;
  }
  final lastIssued = _lastIssuedNumericId[categoryDigit] ?? 0;
  var candidate = Random.secure().nextInt(999999999) + 1;
  if (candidate <= highest) candidate = highest + 1;
  if (candidate <= lastIssued) candidate = lastIssued + 1;
  if (candidate > 999999999) {
    throw StateError(
      'Numeric ID range exhausted for category $categoryDigit.',
    );
  }
  _lastIssuedNumericId[categoryDigit] = candidate;
  return '$categoryDigit${candidate.toString().padLeft(9, '0')}';
}
