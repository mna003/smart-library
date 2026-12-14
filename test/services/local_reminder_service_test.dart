import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/models/library_models.dart';
import 'package:smart_library/services/local_reminder_service.dart';

class _Scheduler implements ReminderSchedulerApi {
  bool permission = true;
  final Map<int, DateTime> scheduled = {};
  int cancelAllCalls = 0;
  @override
  Future<bool> requestPermission() async => permission;
  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime at,
  }) async {
    scheduled[id] = at;
  }

  @override
  Future<void> cancel(int id) async {
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    scheduled.clear();
    cancelAllCalls++;
  }
}

class _Prefs extends ReminderPreferenceStore {
  final values = <String, ReminderPreferences>{};
  @override
  Future<ReminderPreferences> read(String uid) async =>
      values[uid] ?? const ReminderPreferences();
  @override
  Future<void> write(String uid, ReminderPreferences value) async {
    values[uid] = value;
  }
}

IssuedBookModel _loan(String id, DateTime due, {String status = 'active'}) =>
    IssuedBookModel(
      id: id,
      studentId: 's1',
      bookId: 'b1',
      status: status,
      issuedAt: due.subtract(const Duration(days: 14)),
      dueAt: due,
      bookTitle: 'Private title',
    );

void main() {
  final now = DateTime.utc(2026, 1, 1);
  late _Scheduler scheduler;
  late _Prefs prefs;
  late LocalReminderService service;
  setUp(() {
    scheduler = _Scheduler();
    prefs = _Prefs();
    service = LocalReminderService(
      scheduler: scheduler,
      preferences: prefs,
      clock: () => now,
    );
  });

  test(
    'schedules stable due-soon and overdue reminders once, skipping past dates',
    () async {
      await service.sync('s1', [
        _loan('due', now.add(const Duration(days: 5))),
      ], preferences: const ReminderPreferences(enabled: true));
      final firstIds = scheduler.scheduled.keys.toSet();
      expect(firstIds.length, 4);
      await service.sync('s1', [
        _loan('due', now.add(const Duration(days: 5))),
      ], preferences: const ReminderPreferences(enabled: true));
      expect(scheduler.scheduled.keys.toSet(), firstIds);
      await service.sync('s1', [
        _loan('due', now.add(const Duration(days: 5)), status: 'returned'),
      ], preferences: const ReminderPreferences(enabled: true));
      expect(scheduler.scheduled, isEmpty);
    },
  );

  test('extension dates reschedule, account changes cancel stale notifications, and disabled preferences clear schedules', () async {
    await service.sync('s1', [
      _loan('due', now.add(const Duration(days: 5))),
    ], preferences: const ReminderPreferences(enabled: true));
    final original = Map<int, DateTime>.from(scheduler.scheduled);
    await service.sync('s1', [
      _loan('due', now.add(const Duration(days: 12))),
    ], preferences: const ReminderPreferences(enabled: true));
    expect(scheduler.scheduled.keys, original.keys);
    expect(scheduler.scheduled.values.toSet(), isNot(original.values.toSet()));
    await service.sync('s2', [
      _loan('other', now.add(const Duration(days: 5))),
    ], preferences: const ReminderPreferences(enabled: true));
    expect(scheduler.scheduled.keys, hasLength(4));
    await service.sync('s2', [
      _loan('other', now.add(const Duration(days: 5))),
    ], preferences: const ReminderPreferences());
    expect(scheduler.scheduled, isEmpty);
  });

  test(
    'permission denial persists disabled state and logout clears schedules',
    () async {
      scheduler.permission = false;
      final saved = await service.setPreferences(
        's1',
        const ReminderPreferences(enabled: true),
      );
      expect(saved.enabled, isFalse);
      expect((await prefs.read('s1')).enabled, isFalse);
      await service.sync('s1', [
        _loan('due', now.add(const Duration(days: 5))),
      ], preferences: const ReminderPreferences(enabled: true));
      await service.signOut();
      expect(scheduler.scheduled, isEmpty);
    },
  );
}
