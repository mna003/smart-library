import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/library_models.dart';

class ReminderPreferences {
  const ReminderPreferences({
    this.enabled = false,
    this.dueSoon = true,
    this.overdue = true,
  });
  final bool enabled, dueSoon, overdue;
}

abstract interface class ReminderSchedulerApi {
  Future<bool> requestPermission();
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime at,
  });
  Future<void> cancel(int id);
  Future<void> cancelAll();
}

class PluginReminderScheduler implements ReminderSchedulerApi {
  PluginReminderScheduler({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();
  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  Future<void> _initialize() async {
    if (_initialized) return;
    tzdata.initializeTimeZones();
    final timezone = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(timezone.identifier));
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _initialized = true;
  }

  @override
  Future<bool> requestPermission() async {
    await _initialize();
    return await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission() ??
        true;
  }

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime at,
  }) async {
    await _initialize();
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'loan_reminders',
          'Loan reminders',
          channelDescription: 'Private reminders about library due dates',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<void> cancel(int id) async {
    await _initialize();
    await _plugin.cancel(id: id);
  }

  @override
  Future<void> cancelAll() async {
    await _initialize();
    await _plugin.cancelAll();
  }
}

class ReminderPreferenceStore {
  Future<ReminderPreferences> read(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    return ReminderPreferences(
      enabled: prefs.getBool('reminders.$uid.enabled') ?? false,
      dueSoon: prefs.getBool('reminders.$uid.dueSoon') ?? true,
      overdue: prefs.getBool('reminders.$uid.overdue') ?? true,
    );
  }

  Future<void> write(String uid, ReminderPreferences value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('reminders.$uid.enabled', value.enabled);
    await prefs.setBool('reminders.$uid.dueSoon', value.dueSoon);
    await prefs.setBool('reminders.$uid.overdue', value.overdue);
  }
}

class LocalReminderService {
  LocalReminderService({
    ReminderSchedulerApi? scheduler,
    ReminderPreferenceStore? preferences,
    DateTime Function()? clock,
  }) : _scheduler = scheduler ?? PluginReminderScheduler(),
       _preferences = preferences ?? ReminderPreferenceStore(),
       _clock = clock ?? DateTime.now;
  final ReminderSchedulerApi _scheduler;
  final ReminderPreferenceStore _preferences;
  final DateTime Function() _clock;
  String? _currentUid;

  Future<ReminderPreferences> preferencesFor(String uid) =>
      _preferences.read(uid);

  Future<ReminderPreferences> setPreferences(
    String uid,
    ReminderPreferences value,
  ) async {
    if (value.enabled && !await _scheduler.requestPermission()) {
      final denied = ReminderPreferences(
        enabled: false,
        dueSoon: value.dueSoon,
        overdue: value.overdue,
      );
      await _preferences.write(uid, denied);
      await _scheduler.cancelAll();
      return denied;
    }
    await _preferences.write(uid, value);
    return value;
  }

  Future<void> sync(
    String uid,
    Iterable<IssuedBookModel> loans, {
    required ReminderPreferences preferences,
  }) async {
    if (_currentUid != uid) {
      await _scheduler.cancelAll();
      _currentUid = uid;
    }
    await _scheduler.cancelAll();
    if (!preferences.enabled) return;
    final now = _clock();
    for (final loan in loans.where(
      (loan) => loan.status == 'active' && loan.dueAt != null,
    )) {
      final due = loan.dueAt!;
      final reminders = <(String, DateTime, bool)>[
        ('due_3d', due.subtract(const Duration(days: 3)), true),
        ('due_1d', due.subtract(const Duration(days: 1)), true),
        ('due_today', due, true),
        ('overdue_1d', due.add(const Duration(days: 1)), false),
      ];
      for (final (kind, at, isDueSoon) in reminders) {
        if (at.isBefore(now) ||
            (isDueSoon ? !preferences.dueSoon : !preferences.overdue)) {
          continue;
        }
        await _scheduler.schedule(
          id: _stableId(loan.id, kind),
          title: 'Library loan reminder',
          body: 'A borrowed book is approaching its due date or is overdue.',
          at: at,
        );
      }
    }
  }

  Future<void> signOut() async {
    await _scheduler.cancelAll();
    _currentUid = null;
  }

  int _stableId(String loan, String kind) {
    var hash = 2166136261;
    for (final code in '$loan:$kind'.codeUnits) {
      hash = ((hash ^ code) * 16777619) & 0x7fffffff;
    }
    return hash;
  }
}
