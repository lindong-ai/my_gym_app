import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationHelper {
  static final _notifications = FlutterLocalNotificationsPlugin();

  static Future<void> init() async {
    if (Platform.isWindows || Platform.isLinux) return;
    
    tz.initializeTimeZones();
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    );
    
    // ✅ 修复 1：根据报错，将参数名改为 settings
    await _notifications.initialize(settings: settings);
  }

  static Future<void> scheduleNotification({required int seconds, required String title, required String body}) async {
    if (Platform.isWindows || Platform.isLinux) {
      print('💻 [模拟通知] $title: $body');
      return; 
    }

    try {
      final scheduledTime = tz.TZDateTime.now(tz.local).add(Duration(seconds: seconds));

      // ✅ 修复 2：全部改用命名参数 (id:, scheduledDate: 等)
      // ✅ 修复 3：移除编译器不识别的 uiLocalNotificationDateInterpretation
      await _notifications.zonedSchedule(
        id: 0,
        title: title,
        body: body,
        scheduledDate: scheduledTime,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'gym_timer_channel', '健身计时器',
            importance: Importance.max, 
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle, 
      );
    } catch (e) {
      print('通知失败: $e');
    }
  }

  static Future<void> cancel() async {
    if (Platform.isWindows || Platform.isLinux) return;
    await _notifications.cancelAll();
  }
}