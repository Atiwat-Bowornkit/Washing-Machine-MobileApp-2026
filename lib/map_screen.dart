import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dormitory_detail_screen.dart';
import 'history_screens.dart';
import 'home_screens.dart';
import 'scan_screen.dart';
import 'navbar.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  int _selectedIndex = 3; // 🌟 ลำดับที่ 3 คือแท็บ Map
  GoogleMapController? mapController;
  Set<Marker> _markers = {};

  // พิกัดเริ่มต้น (เช่น ม.พะเยา)
  final LatLng _center = const LatLng(19.0286, 99.8948); 

  @override
  void initState() {
    super.initState();
    _loadDormitories();
  }

  // 🌟 ดึงข้อมูลหอพักทั้งหมดมาทำจุด Marker บนแผนที่
  void _loadDormitories() async {
    QuerySnapshot snapshot = await FirebaseFirestore.instance.collection('DORMITORY').get();
    
    Set<Marker> markers = {};
    for (var doc in snapshot.docs) {
      var data = doc.data() as Map<String, dynamic>;
      double lat = double.tryParse(data['Dormitory_lat']?.toString() ?? '0') ?? 0;
      double lng = double.tryParse(data['Dormitory_lng']?.toString() ?? '0') ?? 0;
      String name = data['Dormitory_name'] ?? 'ไม่ระบุ';
      String dormId = doc.id;

      if (lat != 0 && lng != 0) {
        markers.add(
          Marker(
            markerId: MarkerId(dormId),
            position: LatLng(lat, lng),
            infoWindow: InfoWindow(
              title: name,
              snippet: 'คลิกเพื่อดูเครื่องซักผ้า',
              onTap: () {
                // 🌟 พอกดที่ป้ายชื่อหมุด ให้เปิดไปหน้ารายละเอียดหอพัก
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => DormitoryDetailScreen(
                      dormName: name, 
                      dormId: dormId, 
                      lat: lat, 
                      lng: lng
                    )
                  ),
                );
              },
            ),
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue), // หมุดสีฟ้า
          ),
        );
      }
    }

    setState(() {
      _markers = markers;
    });
  }

  void _onMapCreated(GoogleMapController controller) {
    mapController = controller;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('แผนที่หอพัก', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
      ),
      body: GoogleMap(
        onMapCreated: _onMapCreated,
        initialCameraPosition: CameraPosition(
          target: _center,
          zoom: 15.0,
        ),
        markers: _markers,
        myLocationEnabled: true, // แสดงจุดที่ผู้ใช้อยู่ (ต้องขอ Permission ก่อนในแอปจริง)
        myLocationButtonEnabled: true,
      ),
      bottomNavigationBar: const CustomNavbar(selectedIndex: 3),
    );
  }
}