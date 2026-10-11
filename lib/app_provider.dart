import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'constants.dart';

class AppProvider extends ChangeNotifier {
  bool _notificationsEnabled = true;
  bool _isDarkMode = false;
  String _language = 'th'; // 'th' or 'en'
  StreamSubscription<QuerySnapshot>? _washerSubscription;
  Timer? _cleanupTimer;
  List<QueryDocumentSnapshot> _lastBusyWashers = [];

  bool get notificationsEnabled => _notificationsEnabled;
  bool get isDarkMode => _isDarkMode;
  String get language => _language;

  AppProvider() {
    _loadSettings();
    // 💡 ปิดระบบ Cleanup อัตโนมัติ เพราะ Backend (Firebase/ESP32) เป็นคนจัดการลบฟิลด์เอง
    // _startGlobalCleanupListener();
    // _startCleanupTimer();
  }

  @override
  void dispose() {
    _washerSubscription?.cancel();
    _cleanupTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _notificationsEnabled = prefs.getBool('notifications_enabled') ?? true;
    _isDarkMode = prefs.getBool('is_dark_mode') ?? false;
    _language = prefs.getString('language') ?? 'th';
    notifyListeners();
  }

  // ⏱️ ระบบตั้งเวลาตรวจสอบ (Active Check)
  // ทำการเช็คทุก 10 วินาที เพื่อให้มั่นใจว่าแม้ไม่มีใครกดอะไร เครื่องก็จะเป็นว่างเอง
  void _startCleanupTimer() {
    _cleanupTimer?.cancel();
    _cleanupTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      if (_lastBusyWashers.isNotEmpty) {
        debugPrint("⏱️ Periodic cleanup checking ${_lastBusyWashers.length} machines...");
        _checkAndCleanupWashers(_lastBusyWashers);
      }
    });
  }

  // 🔄 ระบบ Global Cleanup Listener
  void _startGlobalCleanupListener() {
    _washerSubscription?.cancel();
    _washerSubscription = FirebaseFirestore.instance
        .collection(AppConstants.colWasher)
        .where('Washer_status', isEqualTo: 'busy')
        .snapshots()
        .listen((snapshot) {
      _lastBusyWashers = snapshot.docs;
      _checkAndCleanupWashers(snapshot.docs);
    });
  }

  // 🚀 ระบบจัดการเมื่อเครื่องซักเสร็จ (เหลือเพียงการแจ้งเตือน)
  Future<void> forceCleanupWasher(String washerId, String washerName, String? userId) async {
    try {
      // 💡 ปิดการสั่ง Update/Delete เพราะ Backend จัดการแล้ว
      /*
      await FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(washerId).update({
        'Washer_status': 'ready',
        'Washer_command': 2, // สั่งหยุด
        'Washer_finish_time': FieldValue.delete(),
        'Current_User_ID': FieldValue.delete(),
      });
      */

      if (_notificationsEnabled && userId != null) {
        await FirebaseFirestore.instance
            .collection(AppConstants.colUser)
            .doc(userId)
            .collection(AppConstants.colNotification)
            .add({
          'title': 'การซักผ้าเสร็จสิ้น',
          'subtitle': 'เครื่องซักผ้า $washerName ทำงานเสร็จสิ้นแล้ว กรุณารับผ้าของท่านที่เครื่อง',
          'timestamp': Timestamp.now(),
          'type': 'wash',
          'is_unread': true,
        });
      }
      debugPrint("✅ Forced cleanup for washer: $washerId");
    } catch (e) {
      debugPrint("❌ Force cleanup error (May be normal due to rules): $e");
    }
  }

  Future<void> _checkAndCleanupWashers(List<QueryDocumentSnapshot> docs) async {
    final now = DateTime.now();
    
    for (var doc in docs) {
      final data = doc.data() as Map<String, dynamic>;
      final Timestamp? finishTime = data['Washer_finish_time'];
      
      // ถ้าเวลาปัจจุบัน "เลย" เวลาที่ซักเสร็จไปแล้ว
      if (finishTime != null && now.isAfter(finishTime.toDate())) {
        forceCleanupWasher(doc.id, data['Washer_name'] ?? 'เครื่องซักผ้า', data['Current_User_ID']);
      }
    }
  }

  Future<void> setNotificationsEnabled(bool value) async {
    _notificationsEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notifications_enabled', value);
    notifyListeners();
  }

  Future<void> setDarkMode(bool value) async {
    _isDarkMode = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_dark_mode', value);
    notifyListeners();
  }

  Future<void> setLanguage(String value) async {
    _language = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('language', value);
    notifyListeners();
  }

  String translate(String th, String en) {
    return _language == 'th' ? th : en;
  }
}
