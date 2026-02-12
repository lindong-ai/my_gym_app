import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationHelper {
  static final _notifications = FlutterLocalNotificationsPlugin();

  static Future<void> init() async {
    // 电脑端跳过，防止报错
    if (Platform.isWindows || Platform.isLinux) return;

    tz.initializeTimeZones();
    
    // ✅ 修复：必须使用 settings 命名参数
    await _notifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      )
    );
  }

  static Future<void> scheduleNotification({
    required int seconds, 
    required String title, 
    required String body
  }) async {
    // 电脑端拦截
    if (Platform.isWindows || Platform.isLinux) {
      print('💻 [模拟通知] $title: $body');
      return; 
    }

    try {
      final scheduledTime = tz.TZDateTime.now(tz.local).add(Duration(seconds: seconds));

      // ✅ 修复：所有参数带名字，移除旧版参数
      await _notifications.zonedSchedule(
        id: 0, 
        title: title, 
        body: body, 
        scheduledDate: scheduledTime, 
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'gym_timer_channel', 
            '健身计时器', 
            importance: Importance.max, 
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, 
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (e) {
      print('通知失败: $e');
    }
  }

  // ✅ 修复：必须有这个方法
  static Future<void> cancel() async {
    if (Platform.isWindows || Platform.isLinux) return;
    await _notifications.cancelAll();
  }
}