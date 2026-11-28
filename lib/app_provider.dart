import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'constants.dart';
import 'washer_service.dart';

class AppProvider extends ChangeNotifier {
  bool _notificationsEnabled = true;
  bool _isDarkMode = false;
  String _language = 'th'; // 'th' or 'en'
  StreamSubscription<QuerySnapshot>? _washerSubscription;
  StreamSubscription<User?>? _authSubscription;
  Timer? _cleanupTimer;
  final Set<String> _finishing = {};
  List<QueryDocumentSnapshot> _lastBusyWashers = [];

  bool get notificationsEnabled => _notificationsEnabled;
  bool get isDarkMode => _isDarkMode;
  String get language => _language;

  AppProvider() {
    _loadSettings();
    // ตัวเฝ้าเครื่องซักผ้าเริ่มหลัง Firebase พร้อม → startWasherWatcher() (เรียกจาก SplashScreen)
  }

  @override
  void dispose() {
    _washerSubscription?.cancel();
    _authSubscription?.cancel();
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

  // ============================================================
  // 🔄 ตัวเฝ้าเครื่องซักผ้า: ปิดรอบที่หมดเวลาให้อัตโนมัติ
  // ไม่ต้องรอให้คนที่กดซักเปิดแอปเข้ามาดู — แอปของใครก็ได้ที่เปิดอยู่จะช่วยปิดรอบ
  // ============================================================
  void startWasherWatcher() {
    if (_authSubscription != null) return; // เริ่มแล้ว
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      _washerSubscription?.cancel();
      _washerSubscription = null;
      _cleanupTimer?.cancel();
      _lastBusyWashers = [];
      if (user == null) return; // ยังไม่ login → rules ไม่ให้อ่าน

      _washerSubscription = FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .where('Washer_status', whereIn: AppConstants.washerBusyValues)
          .snapshots()
          .listen(
        (snapshot) {
          _lastBusyWashers = snapshot.docs;
          _checkAndCleanupWashers(snapshot.docs);
        },
        onError: (e) => debugPrint('Washer watcher error: $e'),
      );

      // เช็คซ้ำทุก 5 วินาที เพราะ snapshot จะไม่ยิงตอน "เวลาผ่านไป" เฉยๆ
      _cleanupTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (_lastBusyWashers.isNotEmpty) _checkAndCleanupWashers(_lastBusyWashers);
      });
    });
  }

  Future<void> _checkAndCleanupWashers(List<QueryDocumentSnapshot> docs) async {
    final now = DateTime.now();
    for (final doc in docs) {
      final data = doc.data() as Map<String, dynamic>;
      final Timestamp? finishTime = data['Washer_finish_time'];
      if (finishTime == null || now.isBefore(finishTime.toDate().add(WasherService.grace))) continue;
      if (!_finishing.add(doc.id)) continue; // กำลังปิดอยู่แล้ว
      forceCleanupWasher(doc.id, data['Washer_name'] ?? 'เครื่องซักผ้า').whenComplete(() => _finishing.remove(doc.id));
    }
  }

  /// ปิดรอบซักที่หมดเวลา (transaction — ปิดได้ครั้งเดียวแม้หลายคนพยายามพร้อมกัน)
  Future<void> forceCleanupWasher(String washerId, String washerName) async {
    final userId = await WasherService.finishIfExpired(washerId);
    if (userId == null) return;
    debugPrint("✅ Finished expired cycle: $washerId");
    await WasherService.notifyWashDone(userId, washerName);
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
