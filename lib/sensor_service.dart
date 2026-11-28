import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

import 'constants.dart';

/// ค่าเซนเซอร์ล่าสุดของเครื่องซักผ้า จาก Realtime Database (washers/{Washer_ID})
/// ESP32 เขียนทับทุก 1 วินาที
class LiveSensorData {
  final double? currentA;
  final bool isRunning;
  final double? flowRateLpm;
  final double? totalVolumeL;
  final double? weightKg;
  final bool hasClothes;
  final double? thresholdG; // เกณฑ์ "มีผ้า" ที่ ESP32 ใช้จริง (กรัม)
  final DateTime? updatedAt;

  const LiveSensorData({
    this.currentA,
    this.isRunning = false,
    this.flowRateLpm,
    this.totalVolumeL,
    this.weightKg,
    this.hasClothes = false,
    this.thresholdG,
    this.updatedAt,
  });

  static const empty = LiveSensorData();

  bool get hasData => updatedAt != null;

  /// ESP32 ส่งค่า load cell มาหรือไม่ (ปิดไว้ด้วย USE_LOADCELL = false ตอนยังไม่ติดตั้ง)
  bool get hasLoadCell => weightKg != null;

  /// ESP32 ไม่ได้ส่งค่ามานานเกินกำหนด
  bool get isStale =>
      updatedAt == null ||
      DateTime.now().difference(updatedAt!).inSeconds > AppConstants.sensorStaleSeconds;

  static double? _num(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  static Map<Object?, Object?> _map(Object? v) => v is Map ? v : const {};

  static DateTime? _time(Object? v) {
    if (v is String) return DateTime.tryParse(v)?.toLocal();
    if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
    return null;
  }

  factory LiveSensorData.fromValue(Object? value) {
    final root = _map(value);
    final current = _map(root['current']);
    final water = _map(root['water_flow']);
    final load = _map(root['load_cell']);

    DateTime? latest;
    for (final t in [_time(current['updated_at']), _time(water['updated_at']), _time(load['updated_at'])]) {
      if (t != null && (latest == null || t.isAfter(latest))) latest = t;
    }

    return LiveSensorData(
      currentA: _num(current['value_A']),
      isRunning: current['is_running'] == true,
      flowRateLpm: _num(water['flow_rate_Lpm']),
      totalVolumeL: _num(water['total_volume_L']),
      weightKg: _num(load['weight_kg']),
      hasClothes: load['has_clothes'] == true,
      thresholdG: _num(load['threshold_g']),
      updatedAt: latest,
    );
  }
}

class SensorService {
  SensorService._();

  static FirebaseDatabase get _db =>
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: AppConstants.rtdbUrl);

  static DatabaseReference washerRef(String washerId) =>
      _db.ref('${AppConstants.rtdbWashers}/$washerId');

  static Stream<LiveSensorData> watch(String washerId) =>
      washerRef(washerId).onValue.map((event) => LiveSensorData.fromValue(event.snapshot.value));
}
