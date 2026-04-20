import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart'; 
import 'dormitory_detail_screen.dart';
import 'history_screens.dart'; 
import 'topup_screen.dart';
import 'map_screen.dart'; 
import 'scan_screen.dart';
import 'navbar.dart'; 
import 'notification_list_screen.dart'; // 🌟 นำเข้าหน้าต่างแจ้งเตือนใหม่

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final User? currentUser = FirebaseAuth.instance.currentUser;
  Position? _currentPosition;

  @override
  void initState() {
    super.initState();
    _getUserLocation(); 
    _cleanupExpiredWashers();
  }

  Future<void> _getUserLocation() async {
    bool serviceEnabled;
    LocationPermission permission;
    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return; 
    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }
    if (permission == LocationPermission.deniedForever) return;
    Position position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
    if (mounted) setState(() => _currentPosition = position);
  }

  Future<void> _cleanupExpiredWashers() async {
    try {
      QuerySnapshot snapshot = await FirebaseFirestore.instance
          .collection('WASHER')
          .where('Washer_status', isEqualTo: 'busy')
          .get();
      for (var doc in snapshot.docs) {
        var data = doc.data() as Map<String, dynamic>;
        Timestamp? finishTime = data['Washer_finish_time'];
        if (finishTime != null && DateTime.now().isAfter(finishTime.toDate())) {
          await FirebaseFirestore.instance.collection('WASHER').doc(doc.id).update({
            'Washer_status': 'ready',
            'Washer_command': 0, 
            'Washer_finish_time': FieldValue.delete(),
          });
        }
      }
    } catch (e) {
      debugPrint('Error cleanup: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildWalletCard(),
            _buildDormListHeader(),
            Expanded(child: _buildDormList()),
          ],
        ),
      ),
      bottomNavigationBar: const CustomNavbar(selectedIndex: 0),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(25, 20, 25, 15),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.blueAccent, width: 2)),
            child: const CircleAvatar(backgroundColor: Colors.white, child: Icon(Icons.person, color: Colors.blueAccent)),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: StreamBuilder<DocumentSnapshot>(
              stream: FirebaseFirestore.instance.collection('USER').doc(currentUser?.uid).snapshots(),
              builder: (context, snapshot) {
                String userName = 'กำลังโหลด...';
                if (snapshot.hasData && snapshot.data!.exists) {
                  var data = snapshot.data!.data() as Map<String, dynamic>;
                  userName = data['User_name'] ?? 'ผู้ใช้ทั่วไป';
                }
                return Text(
                  userName, 
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                );
              },
            ),
          ),
          // 🌟 ปุ่มรายการแจ้งเตือนที่เพิ่มเข้ามาใหม่
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4))],
            ),
            child: IconButton(
              icon: const Icon(Icons.notifications_outlined, color: Colors.black87),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const NotificationListScreen()),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWalletCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 25.0, vertical: 10),
      padding: const EdgeInsets.all(25.0),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [Colors.blueAccent.shade700, Colors.lightBlueAccent.shade400], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Colors.blueAccent.withOpacity(0.3), blurRadius: 15, offset: const Offset(0, 8))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('ยอดเงินคงเหลือ', style: TextStyle(fontSize: 14, color: Colors.white70)),
              const SizedBox(height: 5),
              StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance.collection('USER').doc(currentUser?.uid).snapshots(),
                builder: (context, snapshot) {
                  String balance = '0';
                  if (snapshot.hasData && snapshot.data!.exists) {
                    var data = snapshot.data!.data() as Map<String, dynamic>;
                    balance = data['User_balance']?.toString() ?? '0';
                  }
                  return Text('฿ $balance', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white));
                },
              ),
            ],
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white, 
              foregroundColor: Colors.blueAccent.shade700, 
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))
            ),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const TopupScreen())),
            child: const Text('+ เติมเงิน', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildDormListHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(25, 25, 25, 15),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('เลือกหอพัก', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          if (_currentPosition == null)
            const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
          else
            const Icon(Icons.my_location, color: Colors.blueAccent, size: 20),
        ],
      ),
    );
  }

  Widget _buildDormList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('DORMITORY').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        var dorms = snapshot.data?.docs.toList() ?? [];

        if (_currentPosition != null) {
          dorms.sort((a, b) {
            var dataA = a.data() as Map<String, dynamic>;
            var dataB = b.data() as Map<String, dynamic>;
            
            double latA = double.tryParse(dataA['Dormitory_lat']?.toString() ?? '0') ?? 0;
            double lngA = double.tryParse(dataA['Dormitory_lng']?.toString() ?? '0') ?? 0;
            double latB = double.tryParse(dataB['Dormitory_lat']?.toString() ?? '0') ?? 0;
            double lngB = double.tryParse(dataB['Dormitory_lng']?.toString() ?? '0') ?? 0;

            if (latA == 0 || latB == 0) return 0; 

            double distA = Geolocator.distanceBetween(_currentPosition!.latitude, _currentPosition!.longitude, latA, lngA);
            double distB = Geolocator.distanceBetween(_currentPosition!.latitude, _currentPosition!.longitude, latB, lngB);

            return distA.compareTo(distB); 
          });
        }

        return ListView.builder(
          itemCount: dorms.length,
          padding: const EdgeInsets.symmetric(horizontal: 25.0),
          itemBuilder: (context, index) {
            var dormData = dorms[index].data() as Map<String, dynamic>;
            String dormName = dormData['Dormitory_name'] ?? 'ไม่ระบุ';
            double lat = double.tryParse(dormData['Dormitory_lat']?.toString() ?? '0') ?? 0;
            double lng = double.tryParse(dormData['Dormitory_lng']?.toString() ?? '0') ?? 0;

            String distanceText = '';
            if (_currentPosition != null && lat != 0 && lng != 0) {
              double distanceInMeters = Geolocator.distanceBetween(_currentPosition!.latitude, _currentPosition!.longitude, lat, lng);
              distanceText = 'ห่าง ${(distanceInMeters / 1000).toStringAsFixed(1)} กม.'; 
            }

            return Card(
              margin: const EdgeInsets.only(bottom: 15),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              child: ListTile(
                leading: const Icon(Icons.domain, color: Colors.blueAccent),
                title: Text(dormName, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: distanceText.isNotEmpty 
                    ? Padding(
                        padding: const EdgeInsets.only(top: 4.0),
                        child: Row(
                          children: [
                            const Icon(Icons.location_on, size: 14, color: Colors.grey),
                            const SizedBox(width: 4),
                            Text(distanceText, style: const TextStyle(color: Colors.grey, fontSize: 13)),
                          ],
                        ),
                      ) 
                    : null,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context, 
                  MaterialPageRoute(builder: (context) => DormitoryDetailScreen(
                    dormName: dormName, 
                    dormId: dorms[index].id, 
                    lat: lat, 
                    lng: lng
                  ))
                ),
              ),
            );
          },
        );
      },
    );
  }
}