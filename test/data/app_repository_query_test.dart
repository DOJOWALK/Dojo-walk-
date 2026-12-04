import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:walk_manager_pro/data/app_data.dart';
import 'package:walk_manager_pro/data/app_repository.dart';
import 'package:walk_manager_pro/data/walk_status_engine.dart';
import 'package:walk_manager_pro/utils/business_time.dart';

WalkRecord record({
  required String id,
  required DateTime scheduledAt,
  DateTime? finishedAt,
  String status = WalkStatusEngine.completedStatus,
  bool unavailable = false,
}) => WalkRecord(
  id: id,
  customerId: 'customer-1',
  customerName: 'Customer',
  petName: 'Pet',
  scheduledAt: scheduledAt,
  startedAt: scheduledAt,
  finishedAt: finishedAt,
  status: status,
  customerUnavailable: unavailable,
);

void main() {
  setUpAll(BusinessTime.initialize);

  group('AppRepository owner profile preferences', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('loads the existing default and persists a trimmed owner name', () async {
      expect(
        await AppRepository.instance.loadOwnerProfileName(),
        AppRepository.defaultOwnerProfileName,
      );
      await AppRepository.instance.saveOwnerProfileName('  DOJO WALK Owner  ');
      expect(
        await AppRepository.instance.loadOwnerProfileName(),
        'DOJO WALK Owner',
      );
    });
  });

  group('AppRepository pet name suggestions', () {
    test('returns sorted unique names and preserves the current legacy pet name', () {
      final data = AppData();
      addTearDown(data.dispose);
      data.customers = [
        WalkCustomer(
          id: 'c1', name: 'One', phone: '9876543210', address: '',
          petName: 'Milo', breed: '', age: 2, notes: '', fee: 0,
          days: [1], time: '07:00', durationMinutes: 30, active: true,
          pets: const [
            CustomerPet(id: 'p1', name: 'Zara'),
            CustomerPet(id: 'p2', name: 'Milo'),
          ],
        ),
        WalkCustomer(
          id: 'c2', name: 'Two', phone: '9876543211', address: '',
          petName: 'Bruno', breed: '', age: 1, notes: '', fee: 0,
          days: [2], time: '08:00', durationMinutes: 30, active: true,
          pets: const [CustomerPet(id: 'p3', name: 'Bruno')],
        ),
      ];

      expect(
        AppRepository.instance.petNameSuggestions(data, include: ' Legacy '),
        ['Bruno', 'Legacy', 'Milo', 'Zara'],
      );
      expect(AppRepository.instance.customerIds(data), ['c1', 'c2']);
      expect(AppRepository.instance.petIds(data), ['p1', 'p2', 'p3']);
    });
  });

  group('AppRepository notification queries', () {
    test('returns missed walk alerts in newest scheduled order', () {
      final data = AppData();
      addTearDown(data.dispose);
      final day = BusinessTime.at(2026, 12, 4);
      data.walks = [
        record(
          id: 'missed-early',
          scheduledAt: day.add(const Duration(hours: 8)),
          status: WalkStatusEngine.missedStatus,
        ),
        record(
          id: 'completed',
          scheduledAt: day.add(const Duration(hours: 9)),
          finishedAt: day.add(const Duration(hours: 9, minutes: 30)),
        ),
        record(
          id: 'missed-late',
          scheduledAt: day.add(const Duration(hours: 10)),
          status: WalkStatusEngine.missedStatus,
        ),
      ];

      expect(
        AppRepository.instance.missedWalkRecords(data).map((item) => item.id),
        ['missed-late', 'missed-early'],
      );
    });
  });

  group('AppRepository walk history queries', () {
    test('filters completed, missed, unavailable and upcoming consistently', () {
      final completed = record(
        id: 'completed',
        scheduledAt: DateTime(2026, 12, 4, 8),
        finishedAt: DateTime(2026, 12, 4, 8, 30),
      );
      final missed = record(
        id: 'missed',
        scheduledAt: DateTime(2026, 12, 4, 9),
        finishedAt: DateTime(2026, 12, 4, 11),
        status: WalkStatusEngine.missedStatus,
      );
      final unavailable = record(
        id: 'unavailable',
        scheduledAt: DateTime(2026, 12, 4, 10),
        finishedAt: DateTime(2026, 12, 4, 10, 5),
        status: WalkStatusEngine.unavailableStatus,
        unavailable: true,
      );
      final all = [completed, missed, unavailable];

      expect(
        AppRepository.instance.filterWalkHistoryRecords(
          all, filter: WalkStatusEngine.completedStatus,
        ).map((item) => item.id),
        ['completed'],
      );
      expect(
        AppRepository.instance.filterWalkHistoryRecords(
          all, filter: WalkStatusEngine.missedStatus,
        ).map((item) => item.id),
        ['missed'],
      );
      expect(
        AppRepository.instance.filterWalkHistoryRecords(
          all, filter: 'unavailable',
        ).map((item) => item.id),
        ['unavailable'],
      );
      expect(
        AppRepository.instance.filterWalkHistoryRecords(
          all, filter: 'upcoming',
        ),
        isEmpty,
      );
      expect(
        AppRepository.instance.filterWalkHistoryRecords(
          all, filter: 'all',
        ),
        all,
      );
    });

    test('returns only finished records for a day in scheduled order', () {
      final data = AppData();
      addTearDown(data.dispose);
      final day = BusinessTime.at(2026, 12, 4);
      data.walks = [
        record(
          id: 'late',
          scheduledAt: day.add(const Duration(hours: 10)),
          finishedAt: day.add(const Duration(hours: 10, minutes: 30)),
        ),
        record(
          id: 'unfinished',
          scheduledAt: day.add(const Duration(hours: 9)),
        ),
        record(
          id: 'early',
          scheduledAt: day.add(const Duration(hours: 8)),
          finishedAt: day.add(const Duration(hours: 8, minutes: 30)),
        ),
        record(
          id: 'other-day',
          scheduledAt: day.add(const Duration(days: 1)),
          finishedAt: day.add(const Duration(days: 1, minutes: 30)),
        ),
      ];

      expect(
        AppRepository.instance.walkRecordsOnDay(data, day).map((item) => item.id),
        ['early', 'late'],
      );
      expect(
        AppRepository.instance.completedWalksFinishedOnDay(data, day),
        2,
      );
    });
  });
}
