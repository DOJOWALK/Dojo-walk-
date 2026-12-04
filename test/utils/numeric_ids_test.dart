import 'package:flutter_test/flutter_test.dart';
import 'package:walk_manager_pro/utils/numeric_ids.dart';

void main() {
  test('record categories have stable numeric prefixes', () {
    expect(NumericIdCategory.booking.digit, 1);
    expect(NumericIdCategory.customer.digit, 2);
    expect(NumericIdCategory.pet.digit, 3);
    expect(NumericIdCategory.walk.digit, 4);
    expect(NumericIdCategory.makeupWalk.digit, 5);
    expect(NumericIdCategory.finance.digit, 6);
  });

  test('generated IDs are ten digits and match their category', () {
    final bookingId = nextNumericId(NumericIdCategory.booking, const []);
    final customerId = nextNumericId(NumericIdCategory.customer, const []);
    final petId = nextNumericId(NumericIdCategory.pet, const []);
    final walkId = nextNumericId(NumericIdCategory.walk, const []);
    final makeupId = nextNumericId(NumericIdCategory.makeupWalk, const []);
    final financeId = nextNumericId(NumericIdCategory.finance, const []);

    for (final id in [
      bookingId, customerId, petId, walkId, makeupId, financeId,
    ]) {
      expect(id, matches(RegExp(r'^\d{10}$')));
    }
    expect(bookingId.startsWith('1'), isTrue);
    expect(customerId.startsWith('2'), isTrue);
    expect(petId.startsWith('3'), isTrue);
    expect(walkId.startsWith('4'), isTrue);
    expect(makeupId.startsWith('5'), isTrue);
    expect(financeId.startsWith('6'), isTrue);
  });

  test('generator avoids duplicate IDs within a category', () {
    final first = nextNumericId(NumericIdCategory.pet, const []);
    final second = nextNumericId(NumericIdCategory.pet, [first]);
    expect(second, isNot(first));
    expect(second.length, 10);
    expect(second.startsWith('3'), isTrue);
  });
}
