import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart'; 
import 'package:cached_network_image/cached_network_image.dart'; // 🌟 เพิ่มบรรทัดนี้
import 'dormitory_detail_screen.dart';
import 'topup_screen.dart';
import 'navbar.dart'; 
import 'notification_list_screen.dart';
import 'constants.dart';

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

  Future<void> _onRefresh() async {
    await _getUserLocation();
    await _cleanupExpiredWashers();
    await Future.delayed(const Duration(milliseconds: 500));
  }

  Future<void> _cleanupExpiredWashers() async {
    try {
      QuerySnapshot snapshot = await FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .where('Washer_status', isEqualTo: 'busy')
          .get();
      
      for (var doc in snapshot.docs) {
        var data = doc.data() as Map<String, dynamic>;
        Timestamp? finishTime = data['Washer_finish_time'];
        String? userId = data['Current_User_ID'];
        String washerName = data['Washer_name'] ?? 'เครื่องซักผ้า';

        if (finishTime != null && DateTime.now().isAfter(finishTime.toDate())) {
          // 1. ล้างสถานะเครื่อง
          await FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(doc.id).update({
            'Washer_status': 'ready',
            'Washer_command': 0, 
            'Washer_finish_time': FieldValue.delete(),
            'Current_User_ID': FieldValue.delete(),
          });

          // 2. ถ้ามี User ID ให้ส่งแจ้งเตือนเข้า List ด้วย
          if (userId != null) {
            await FirebaseFirestore.instance
                .collection(AppConstants.colUser)
                .doc(userId)
                .collection(AppConstants.colNotification)
                .add({
              'title': 'ซักผ้าเสร็จแล้ว! 👕',
              'subtitle': 'เครื่อง $washerName ทำงานเสร็จเรียบร้อยแล้ว อย่าลืมมารับผ้านะครับ',
              'timestamp': Timestamp.now(),
              'type': 'wash',
              'is_unread': true,
            });
          }
        }
      }
    } catch (e) {
      debugPrint('Error cleanup: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppConstants.backgroundColor,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _onRefresh,
          color: AppConstants.primaryColor,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: _buildHeader()),
              SliverToBoxAdapter(child: _buildWalletCard()),
              SliverToBoxAdapter(child: _buildDormListHeader()),
              _buildDormList(),
            ],
          ),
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
          StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance.collection(AppConstants.colUser).doc(currentUser?.uid).snapshots(),
            builder: (context, snapshot) {
              String? imageUrl;
              if (snapshot.hasData && snapshot.data!.exists) {
                imageUrl = (snapshot.data!.data() as Map<String, dynamic>)['User_image_url'];
              }
              return Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppConstants.primaryColor, width: 2)),
                child: CircleAvatar(
                  backgroundColor: Colors.white,
                  backgroundImage: imageUrl != null ? CachedNetworkImageProvider(imageUrl) : null,
                  child: imageUrl == null ? const Icon(Icons.person, color: AppConstants.primaryColor) : null,
                ),
              );
            },
          ),
          const SizedBox(width: 15),
          Expanded(
            child: StreamBuilder<DocumentSnapshot>(
              stream: FirebaseFirestore.instance.collection(AppConstants.colUser).doc(currentUser?.uid).snapshots(),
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
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4))],
            ),
            child: Stack(
              children: [
                IconButton(
                  icon: const Icon(Icons.notifications_outlined, color: Colors.black87),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const NotificationListScreen()),
                    );
                  },
                ),
                // 🌟 จุดสีแจ้งเตือน (Badge)
                StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection(AppConstants.colUser)
                      .doc(currentUser?.uid)
                      .collection(AppConstants.colNotification)
                      .where('is_unread', isEqualTo: true)
                      .limit(1) // เช็คแค่ว่ามีอย่างน้อย 1 อันไหม
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
                      return Positioned(
                        right: 12,
                        top: 12,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: Colors.redAccent,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ],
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
        gradient: LinearGradient(
          colors: [AppConstants.primaryColor, AppConstants.accentColor], 
          begin: Alignment.topLeft, 
          end: Alignment.bottomRight
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: AppConstants.primaryColor.withOpacity(0.3), blurRadius: 15, offset: const Offset(0, 8))],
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
                stream: FirebaseFirestore.instance.collection(AppConstants.colUser).doc(currentUser?.uid).snapshots(),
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
              foregroundColor: AppConstants.primaryColor, 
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
            const Icon(Icons.my_location, color: AppConstants.primaryColor, size: 20),
        ],
      ),
    );
  }

  Widget _buildDormList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection(AppConstants.colDormitory).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SliverFillRemaining(child: Center(child: CircularProgressIndicator()));
        }
        
        var dorms = snapshot.data?.docs.toList() ?? [];
        if (dorms.isEmpty) {
          return SliverFillRemaining(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.domain_disabled, size: 64, color: Colors.grey.shade400),
                  const SizedBox(height: 16),
                  const Text('ไม่มีข้อมูลหอพักในขณะนี้', style: TextStyle(color: Colors.grey, fontSize: 16)),
                ],
              ),
            ),
          );
        }

        if (_currentPosition != null) {
          dorms.sort((a, b) {
            var dataA = a.data() as Map<String, dynamic>;
            var dataB = b.data() as Map<String, dynamic>;
            double latA = double.tryParse(dataA['Dormitory_lat']?.toString() ?? '0') ?? 0;
            double lngA = double.tryParse(dataA['Dormitory_lng']?.toString() ?? '0') ?? 0;
            double latB = double.tryParse(dataB['Dormitory_lat']?.toString() ?? '0') ?? 0;
            double lngB = double.tryParse(dataB['Dormitory_lng']?.toString() ?? '0') ?? 0;
            double distA = Geolocator.distanceBetween(_currentPosition!.latitude, _currentPosition!.longitude, latA, lngA);
            double distB = Geolocator.distanceBetween(_currentPosition!.latitude, _currentPosition!.longitude, latB, lngB);
            return distA.compareTo(distB); 
          });
        }

        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 25.0),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                var dormData = dorms[index].data() as Map<String, dynamic>;
                String dormName = dormData['Dormitory_name'] ?? 'ไม่ระบุ';
                double lat = double.tryParse(dormData['Dormitory_lat']?.toString() ?? '0') ?? 0;
                double lng = double.tryParse(dormData['Dormitory_lng']?.toString() ?? '0') ?? 0;

                String distanceText = '';
                if (_currentPosition != null && lat != 0 && lng != 0) {
                  double straightLineDistance = Geolocator.distanceBetween(_currentPosition!.latitude, _currentPosition!.longitude, lat, lng);
                  double estimatedTravelDistance = straightLineDistance * 1.3; 
                  distanceText = 'ประมาณ ${(estimatedTravelDistance / 1000).toStringAsFixed(1)} กม.'; 
                }

                return Card(
                  margin: const EdgeInsets.only(bottom: 15),
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: Colors.grey.shade100)),
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(15),
                    leading: Container(
                      width: 55,
                      height: 55,
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50, 
                        borderRadius: BorderRadius.circular(15),
                        image: dormData['Dormitory_image_url'] != null
                            ? DecorationImage(
                                image: CachedNetworkImageProvider(dormData['Dormitory_image_url']),
                                fit: BoxFit.cover,
                              )
                            : null,
                      ),
                      child: dormData['Dormitory_image_url'] == null
                          ? const Icon(Icons.domain, color: AppConstants.primaryColor)
                          : null,
                    ),
                    title: Text(dormName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    subtitle: distanceText.isNotEmpty 
                        ? Padding(
                            padding: const EdgeInsets.only(top: 6.0),
                            child: Row(
                              children: [
                                const Icon(Icons.location_on, size: 14, color: Colors.grey),
                                const SizedBox(width: 4),
                                Text(distanceText, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                              ],
                            ),
                          ) 
                        : null,
                    trailing: Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey.shade400),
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
              childCount: dorms.length,
            ),
          ),
        );
      },
    );
  }
}
