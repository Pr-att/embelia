import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'package:embelia/core/local_storage.dart';
import 'package:embelia/core/logger.dart';

/// The reminders someone can turn on. Each fires daily at its [hours], except
/// [guest], which [ReminderService.guestAt] sets once per check-in. Someone who
/// stops checking in then stops hearing about guests.
enum Reminder {
  checkIn('checkInReminder', 100, [9], 'Good morning',
      'A bud is waiting. Your check-in opens it in three taps.'),
  water('waterReminder', 200, [9, 11, 13, 15, 17, 19, 21], 'Water break',
      'Time for a glass of water'),
  guest('guestReminder', 300, [], 'Your garden',
      'Someone landed on your flower.');

  const Reminder(this.key, this._firstId, this.hours, this._title, this._body);

  /// Where its on/off setting is stored.
  final String key;
  final int _firstId;
  final List<int> hours;
  final String _title;
  final String _body;
}

class ReminderService {
  ReminderService(this._storage, {FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final LocalStorage _storage;
  final FlutterLocalNotificationsPlugin _plugin;

  // A drawable in android/app/src/main/res, unused on iPhone.
  static const _icon = 'ic_notification';

  bool isOn(Reminder r) => _storage.getBool(r.key);

  /// Prepares notifications and sets the reminders that are on again. That
  /// keeps their times right after a move or a clock change, and replaces the
  /// old water reminder, which also rang at night.
  Future<void> start() async {
    // Permission is asked for when a reminder is turned on, not on launch.
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_icon),
        iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false),
      ),
    );
    for (final r in Reminder.values) {
      if (r != Reminder.guest && isOn(r)) await _schedule(r);
    }
  }

  /// Turns [reminder] on or off. Returns whether it is on afterwards, which it
  /// is not if the user doesn't allow notifications.
  Future<bool> set(Reminder reminder, bool on) async {
    try {
      final allowed = on && await _allowed();
      allowed ? await _schedule(reminder) : await _cancel(reminder);
      await _storage.setBool(reminder.key, allowed);
      return allowed;
    } catch (e) {
      logger.e('Reminder failed: $e');
      return !on;
    }
  }

  /// Turns every reminder off, for signing out.
  Future<void> stopAll() async {
    for (final r in Reminder.values) {
      await set(r, false);
    }
  }

  Future<bool> _allowed() async =>
      await _plugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true) ??
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission() ??
      false;

  Future<void> _cancel(Reminder r) async {
    // The old hourly water reminder used id 0.
    if (r == Reminder.water) await _plugin.cancel(id: 0);
    if (r == Reminder.guest) await _plugin.cancel(id: r._firstId);
    for (var i = 0; i < r.hours.length; i++) {
      await _plugin.cancel(id: r._firstId + i);
    }
  }

  Future<void> _schedule(Reminder r) async {
    await _cancel(r);
    final now = DateTime.now();
    for (final (i, hour) in r.hours.indexed) {
      await _show(r, r._firstId + i, next(hour, now),
          repeat: DateTimeComponents.time);
    }
  }

  /// Tells of today's guest when it lands [at], if that is wanted and still to
  /// come.
  Future<void> guestAt(DateTime at) async {
    if (!isOn(Reminder.guest)) return;
    await _cancel(Reminder.guest);
    if (at.isAfter(DateTime.now())) {
      await _show(Reminder.guest, Reminder.guest._firstId, at);
    }
  }

  Future<void> _show(Reminder r, int id, DateTime at,
          {DateTimeComponents? repeat}) =>
      _plugin.zonedSchedule(
        id: id,
        title: r._title,
        body: r._body,
        // ponytail: fixed in UTC, so a clock change shifts it by an hour until
        // the app is next opened. Look up the phone's time zone if that matters.
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        matchDateTimeComponents: repeat,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: const NotificationDetails(
          android:
              AndroidNotificationDetails('reminders', 'Reminders', icon: _icon),
          iOS: DarwinNotificationDetails(),
        ),
      );

  /// The next time the clock shows [hour].
  static DateTime next(int hour, DateTime now) {
    final today = DateTime(now.year, now.month, now.day, hour);
    return today.isAfter(now)
        ? today
        : DateTime(now.year, now.month, now.day + 1, hour);
  }
}
