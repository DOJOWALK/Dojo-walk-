/// Generates a readable 10-digit numeric ID for a record category.
/// The first digit identifies the category; the remaining digits are numeric.
final Map<int, int> _lastIssuedNumericId = <int, int>{};

String nextNumericId(int categoryDigit, Iterable<String> existingIds) {
  if (categoryDigit < 1 || categoryDigit > 9) {
    throw ArgumentError.value(categoryDigit, 'categoryDigit');
  }
  var highest = 0;
  for (final id in existingIds) {
    if (id.length != 10 || id.codeUnitAt(0) != 48 + categoryDigit) continue;
    final suffix = int.tryParse(id.substring(1));
    if (suffix != null && suffix > highest) highest = suffix;
  }
  final lastIssued = _lastIssuedNumericId[categoryDigit] ?? 0;
  var candidate = DateTime.now().microsecondsSinceEpoch % 999999999;
  if (candidate <= highest) candidate = highest + 1;
  if (candidate <= lastIssued) candidate = lastIssued + 1;
  if (candidate > 999999999) {
    throw StateError('Numeric ID range exhausted for category ' + categoryDigit.toString() + '.');
  }
  _lastIssuedNumericId[categoryDigit] = candidate;
  return categoryDigit.toString() + candidate.toString().padLeft(9, '0');
}
