import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'constants.dart';
import 'notification_service.dart';

/// Push notification (FCM) ที่ ESP32 ส่งมาเรื่องคิว / ผ้าค้างในเครื่อง
///
/// - เก็บ FCM token ไว้ที่ USER/{uid}.FCM_token ให้ ESP32 อ่านไปส่ง push
/// - ขณะแอปเปิดอยู่ (foreground) FCM จะไม่แสดงแจ้งเตือนเอง จึงแสดงผ่าน local notification
/// - ขณะแอปอยู่เบื้องหลัง/ปิดอยู่ ระบบ Android แสดงแจ้งเตือนให้อัตโนมัติ
class PushService {
  PushService._();

  static StreamSubscription<User?>? _authSub;
  static StreamSubscription<String>? _tokenSub;
  static StreamSubscription<RemoteMessage>? _messageSub;

  static Future<void> init() async {
    if (kIsWeb) return; // เว็บต้องตั้งค่า service worker + VAPID key แยก

    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(alert: true, badge: true, sound: true);

    _messageSub ??= FirebaseMessaging.onMessage.listen((message) {
      final n = message.notification;
      if (n == null) return;
      NotificationService().showNow(n.title ?? '', n.body ?? '');
    });

    _tokenSub ??= messaging.onTokenRefresh.listen((token) {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) _writeToken(uid, token);
    });

    _authSub ??= FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) _saveCurrentToken(user.uid);
    });
  }

  static Future<void> _saveCurrentToken(String uid) async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _writeToken(uid, token);
    } catch (e) {
      debugPrint('⚠️ FCM getToken error: $e');
    }
  }

  static Future<void> _writeToken(String uid, String token) async {
    try {
      await FirebaseFirestore.instance.collection(AppConstants.colUser).doc(uid).update({
        'FCM_token': token,
        'updated_at': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('⚠️ Save FCM token error: $e');
    }
  }

  /// เรียกก่อน signOut เพื่อไม่ให้เครื่องนี้ได้รับ push ของบัญชีเดิม
  static Future<void> clearToken() async {
    if (kIsWeb) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    try {
      if (uid != null) {
        await FirebaseFirestore.instance
            .collection(AppConstants.colUser)
            .doc(uid)
            .update({'FCM_token': FieldValue.delete()});
      }
      await FirebaseMessaging.instance.deleteToken();
    } catch (e) {
      debugPrint('⚠️ Clear FCM token error: $e');
    }
  }
}
