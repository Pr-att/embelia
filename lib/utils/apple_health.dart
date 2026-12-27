import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../localStorage/local_storage.dart';
import 'check_ins.dart';
import 'constants.dart';
import 'score_engine.dart';

/// Sleep and active minutes from Apple Health, when the user connects it. The
/// iOS side is HealthReader in ios/Runner/AppDelegate.swift.
class AppleHealth {
  AppleHealth._();

  static const _channel = MethodChannel('embelia/health');
  static const _key = 'appleHealth';

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static bool get isOn => supported && (LocalStorage.getBool(_key) ?? false);

  /// Turns reading on or off. Returns whether it is on afterwards.
  static Future<bool> set(bool on) async {
    var now = false;
    try {
      now = on && await _channel.invokeMethod<bool>('connect') == true;
    } catch (e) {
      logger.e('Apple Health failed: $e');
    }
    await LocalStorage.setBool(_key, now);
    return now;
  }

  /// The last seven days up to [now], by check-in day. What Apple Health
  /// doesn't know, or the user didn't allow, is null.
  static Future<Map<String, CheckIn>> week(DateTime now) async => {
        for (var i = 0; i < 7; i++)
          if (await _day(DateTime(now.year, now.month, now.day - i))
              case final day?)
            ScoreEngine.localDateString(
                DateTime(now.year, now.month, now.day - i)): day
      };

  static Future<CheckIn?> _day(DateTime day) async {
    try {
      final found =
          await _channel.invokeMapMethod<String, double>('day', times(day));
      return fromPhone(found ?? const {});
    } catch (e) {
      logger.e('Reading Apple Health failed: $e');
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
