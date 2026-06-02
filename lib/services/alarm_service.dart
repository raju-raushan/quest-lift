import 'dart:async';
import 'dart:typed_data';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class AlarmService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static final StreamController<String> alarmPayloadStream = 
      StreamController<String>.broadcast();

  static Future<void> initialize() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await AndroidAlarmManager.initialize();
    }

    const initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
    );

    await _notificationsPlugin.initialize(
      settings: initializationSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        if (response.payload != null) {
          alarmPayloadStream.add(response.payload!);
        }
      },
      onDidReceiveBackgroundNotificationResponse: _notificationTapBackground,
    );
  }

  static Future<void> scheduleQuestAlarm(
      int id, DateTime questTime, String questTitle, {int reminderMinutes = 10}) async {
    DateTime alarmTime = questTime.subtract(Duration(minutes: reminderMinutes));

    // If the reminder time has already passed, schedule it to trigger almost immediately
    if (alarmTime.isBefore(DateTime.now())) {
      alarmTime = DateTime.now().add(const Duration(seconds: 5));
    }

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await AndroidAlarmManager.oneShotAt(
        alarmTime,
        id,
        alarmCallback,
        exact: true,
        wakeup: true,
        rescheduleOnReboot: true,
        params: {'title': questTitle, 'id': id.toString()},
      );
    }
  }

  static Future<void> cancelQuestAlarm(int id) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await AndroidAlarmManager.cancel(id);
    }
  }
}

@pragma('vm:entry-point')
void _notificationTapBackground(NotificationResponse notificationResponse) {
  // Handle tap
}

@pragma('vm:entry-point')
void alarmCallback(int id, Map<String, dynamic> params) async {
  final title = params['title'] ?? 'INCOMING MISSION';
  final questId = params['id'] ?? id.toString();

  final FlutterLocalNotificationsPlugin np = FlutterLocalNotificationsPlugin();
  
  // It's a fresh isolate so we might need to re-initialize the notifications
  const initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');
  const initializationSettings = InitializationSettings(
    android: initializationSettingsAndroid,
  );
  await np.initialize(settings: initializationSettings);

  final androidPlatformChannelSpecifics = AndroidNotificationDetails(
    'quest_alarm_channel',
    'Quest Alarms',
    channelDescription: 'Full screen intent alarms for quests',
    importance: Importance.max,
    priority: Priority.high,
    fullScreenIntent: true,
    additionalFlags: Int32List.fromList([4]), // FLAG_INSISTENT for continuous sound
  );

  final platformChannelSpecifics = NotificationDetails(
    android: androidPlatformChannelSpecifics,
  );

  await np.show(
    id: id,
    title: 'MISSION DUE',
    body: title,
    notificationDetails: platformChannelSpecifics,
    payload: '$questId|SPLIT|$title',
  );
}
