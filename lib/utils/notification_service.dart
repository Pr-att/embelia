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

    await _flutterLocalNotificationsPlugin.initialize(
        settings: initializationSettings);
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
        id: 0,
        title: title,
        body: body,
        notificationDetails: notificationDetails);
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
        id: 0,
        title: title,
        body: body,
        repeatInterval: RepeatInterval.hourly,
        notificationDetails: notificationDetails,
        androidScheduleMode: AndroidScheduleMode.exact);
  }

  Future cancelNotification() async {
    await _flutterLocalNotificationsPlugin.cancelAll();
  }

}
