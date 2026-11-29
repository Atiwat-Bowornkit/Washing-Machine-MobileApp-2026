import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tz; 

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Bangkok')); 

    const AndroidInitializationSettings androidSettings = AndroidInitializationSettings('app_icon');
    const InitializationSettings initSettings = InitializationSettings(android: androidSettings);
    await _notifications.initialize(initSettings);

    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'high_importance_channel',
      'High Importance Notifications',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );

    await _notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    await _notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  // ฟังก์ชันตัวตั้งเวลา
  // ฟังก์ชันตัวตั้งเวลา (เวอร์ชันทะลวงบั๊ก tz.local)
  Future<void> scheduleNotification(int id, String title, String body, DateTime scheduledTime) async {
    // 🌟 1. ดึงโซนเวลาเก็บไว้ในตัวแปรของเราเองเลย (ไม่ง้อ tz.local)
    final bangkokLocation = tz.getLocation('Asia/Bangkok');
    
    // 🌟 2. ใช้ bangkokLocation แทน tz.local ทั้งหมด
    var now = tz.TZDateTime.now(bangkokLocation);
    var scheduledDate = tz.TZDateTime.from(scheduledTime, bangkokLocation);
    
    // ถ้าเวลาที่ส่งมามันผ่านไปแล้ว (เช่น โค้ดหน่วง) ให้บวกเพิ่มไป 5 วินาที
    if (scheduledDate.isBefore(now)) {
      scheduledDate = now.add(const Duration(seconds: 5)); 
    }

    debugPrint("ตั้งเวลาแจ้งเตือนที่: ${scheduledDate.toString()} (เวลาปัจจุบัน: ${now.toString()})");

    await _notifications.zonedSchedule(
      id,
      title,
      body,
      scheduledDate,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'high_importance_channel',
          'High Importance Notifications',
          importance: Importance.max,
          priority: Priority.max,
          icon: 'app_icon',
          category: AndroidNotificationCategory.alarm, // ให้ดังเหมือนนาฬิกาปลุก
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle, 
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  // แสดงแจ้งเตือนทันที (ใช้กับ push ที่เข้ามาขณะเปิดแอปอยู่)
  Future<void> showNow(String title, String body) async {
    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'high_importance_channel',
      'High Importance Notifications',
      importance: Importance.max,
      priority: Priority.max,
      icon: 'app_icon',
    );
    final id = DateTime.now().millisecondsSinceEpoch.remainder(100000);
    await _notifications.show(id, title, body, const NotificationDetails(android: androidDetails));
  }

  // ฟังก์ชันล้างแจ้งเตือนทั้งหมด (ใช้ตอน Logout)
  Future<void> cancelAllNotifications() async {
    await _notifications.cancelAll();
    debugPrint("🧹 All local notifications cleared.");
  }

  // ฟังก์ชันทดสอบ
  Future<void> showImmediateNotification() async {
    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'high_importance_channel',
      'High Importance Notifications',
      importance: Importance.max,
      priority: Priority.max,
      icon: 'app_icon',
    );
    await _notifications.show(999, 'ทดสอบด่วน ', 'ระบบพร้อมแล้ว!', const NotificationDetails(android: androidDetails));
  }
}