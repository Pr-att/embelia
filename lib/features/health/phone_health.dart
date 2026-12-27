import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:embelia/core/local_storage.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/core/logger.dart';
import 'package:embelia/features/tasks/score_engine.dart';

/// Sleep and active minutes from the phone's health app, when the user connects
/// it. The other side is HealthReader, in ios/Runner/AppDelegate.swift and in
/// android/app/src/main/kotlin/com/pratyush/embelia/HealthReader.kt.
class PhoneHealth {
  PhoneHealth(this._storage);
  final LocalStorage _storage;

  static const _channel = MethodChannel('embelia/health');
  // Named after iPhone's, which came first. Renaming it would disconnect people.
  static const _key = 'appleHealth';

  static String get label => defaultTargetPlatform == TargetPlatform.android
      ? 'Health Connect'
      : 'Apple Health';

  /// Shown when it could not be connected.
  static String get refused => defaultTargetPlatform == TargetPlatform.android
      ? "Couldn't connect. This needs Android 9 or newer, the Health Connect "
          'app and your permission.'
      : "Couldn't connect to Apple Health. Try again.";

  bool get supported =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;

  bool get isOn => supported && _storage.getBool(_key);

  /// Turns reading on or off. Returns whether it is on afterwards.
  Future<bool> set(bool on) async {
    var now = false;
    try {
      now = on && await _channel.invokeMethod<bool>('connect') == true;
    } catch (e) {
      logger.e('$label failed: $e');
    }
    await _storage.setBool(_key, now);
    return now;
  }

  /// The last seven days up to [now], by check-in day. What the phone doesn't
  /// know, or the user didn't allow, is null.
  Future<Map<String, CheckIn>> week(DateTime now) async => {
        for (var i = 0; i < 7; i++)
          if (await _day(DateTime(now.year, now.month, now.day - i))
              case final day?)
            ScoreEngine.localDateString(
                DateTime(now.year, now.month, now.day - i)): day
      };

  Future<CheckIn?> _day(DateTime day) async {
    try {
      final found =
          await _channel.invokeMapMethod<String, double>('day', times(day));
      return fromPhone(found ?? const {});
    } catch (e) {
      logger.e('Reading $label failed: $e');
      return null;
    }
  }

  /// A check-in on [day] covers the night before it (6 pm to 2 pm) and the
  /// whole of the previous day.
  static List<double> times(DateTime day) => [
        DateTime(day.year, day.month, day.day - 1, 18),
        DateTime(day.year, day.month, day.day, 14),
        DateTime(day.year, day.month, day.day - 1),
        DateTime(day.year, day.month, day.day),
      ].map((t) => t.millisecondsSinceEpoch.toDouble()).toList();

  static CheckIn? fromPhone(Map<String, double> found) {
    final sleep = found['sleep'];
    final minutes = found['minutes'];
    if (sleep == null && minutes == null) return null;
    return (
      sleep: sleep == null ? null : (sleep * 10).round() / 10,
      minutes: minutes?.round(),
      mood: null,
    );
  }
}
