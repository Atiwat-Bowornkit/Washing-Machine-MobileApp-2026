import 'package:cloud_firestore/cloud_firestore.dart';

/// พิกัดหอพักจาก DORMITORY.Dormitory_location
/// อ่านได้ทุกรูปแบบที่อาจอยู่ในฐานข้อมูล:
///   - Map {"lat": number, "lng": number}  ← รูปแบบตาม Firebase_Structure
///   - GeoPoint                            ← ข้อมูลเก่า
///   - Dormitory_lat / Dormitory_lng       ← ข้อมูลเก่ามาก
class DormLocation {
  final double lat;
  final double lng;

  const DormLocation(this.lat, this.lng);

  static const zero = DormLocation(0, 0);

  bool get isValid => lat != 0 || lng != 0;

  factory DormLocation.fromDoc(Map<String, dynamic> data) {
    final v = data['Dormitory_location'];
    if (v is GeoPoint) return DormLocation(v.latitude, v.longitude);
    if (v is Map) {
      final lat = _toDouble(v['lat'] ?? v['latitude']);
      final lng = _toDouble(v['lng'] ?? v['longitude']);
      if (lat != null && lng != null) return DormLocation(lat, lng);
    }
    final lat = _toDouble(data['Dormitory_lat']);
    final lng = _toDouble(data['Dormitory_lng']);
    if (lat != null && lng != null) return DormLocation(lat, lng);
    return zero;
  }

  static double? _toDouble(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }
}
