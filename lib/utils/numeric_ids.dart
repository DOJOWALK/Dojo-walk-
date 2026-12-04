/// Generates a readable 10-digit numeric ID for a record category.
/// The first digit identifies the category; the remaining digits increment
/// from the highest known ID in that category.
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
  if (highest >= 999999999) {
    throw StateError('Numeric ID range exhausted for category ' + categoryDigit.toString() + '.');
  }
  return categoryDigit.toString() + (highest + 1).toString().padLeft(9, '0');
}
