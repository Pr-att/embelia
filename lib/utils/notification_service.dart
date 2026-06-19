import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationServices {
  final FlutterLocalNotificationsPlugin _flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  final AndroidInitializationSettings _androidInitializationSettings =
      const AndroidInitializationSettings('background');

  // iOS requires its own settings object or initialize() throws
  // "iOS settings must be set when targeting iOS platform". Defaults request
  // alert/badge/sound permission on first launch.
  final DarwinInitializationSettings _iosInitializationSettings =
      const DarwinInitializationSettings();

  Future initialiseNotification() async {
    InitializationSettings initializationSettings = InitializationSettings(
      android: _androidInitializationSettings,
      iOS: _iosInitializationSettings,
    );

    await _flutterLocalNotificationsPlugin.initialize(initializationSettings);
  }

  Future sendNotification(String title, String body) async {
    NotificationDetails notificationDetails = const NotificationDetails(
        android: AndroidNotificationDetails("channelId", "channelName",
            importance: Importance.max,
            priority: Priority.high,
            showWhen: false,
            icon: 'background'),
        iOS: DarwinNotificationDetails());
    await _flutterLocalNotificationsPlugin.show(
        0, title, body, notificationDetails);
  }

  Future scheduleNotification(String title, String body) async {
    NotificationDetails notificationDetails = const NotificationDetails(
        android: AndroidNotificationDetails("channelId", "channelName",
            importance: Importance.max,
            priority: Priority.high,
            showWhen: false,
            icon: 'background'),
        iOS: DarwinNotificationDetails());
    await _flutterLocalNotificationsPlugin.periodicallyShow(
        0, title, body, RepeatInterval.hourly, notificationDetails);
  }

  Future cancelNotification() async {
    await _flutterLocalNotificationsPlugin.cancelAll();
  }

}
