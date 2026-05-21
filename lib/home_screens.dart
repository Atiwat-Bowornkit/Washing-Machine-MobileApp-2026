import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart'; 
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'dormitory_detail_screen.dart';
import 'topup_screen.dart';
import 'navbar.dart'; 
import 'notification_list_screen.dart';
import 'profile_screen.dart';
import 'constants.dart';
import 'app_provider.dart';
import 'wash_screen.dart';
import 'history_screens.dart';
import 'all_dormitories_screen.dart';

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
          await FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(doc.id).update({
            'Washer_status': 'ready',
            'Washer_command': 0, 
            'Washer_finish_time': FieldValue.delete(),
            'Current_User_ID': FieldValue.delete(),
          });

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
    final appProvider = Provider.of<AppProvider>(context);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _onRefresh,
          color: AppConstants.primaryColor,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: _buildHeader(appProvider)),
              SliverToBoxAdapter(child: _buildWalletCard(appProvider)),
              // 🌟 เพิ่มส่วนแสดงเครื่องที่กำลังทำงาน
              SliverToBoxAdapter(
                child: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection(AppConstants.colWasher)
                      .where('Washer_status', isEqualTo: 'busy')
                      .where('Current_User_ID', isEqualTo: currentUser?.uid)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                      return const SizedBox.shrink();
                    }

                    final activeMachines = snapshot.data!.docs;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(25, 20, 25, 10),
                          child: Text(
                            appProvider.translate('กำลังดำเนินการ', 'In Progress'), 
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: -0.5)
                          ),
                        ),
                        SizedBox(
                          height: 200, 
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: activeMachines.length,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            itemBuilder: (context, index) {
                              var data = activeMachines[index].data() as Map<String, dynamic>;
                              String washerId = activeMachines[index].id;
                              String dormId = data['Dormitory_ID'] ?? ''; 
                              String washerName = data['Washer_name'] ?? 'Machine';
                              String location = data['Washer_location'] ?? appProvider.translate('ไม่ระบุตำแหน่ง', 'Unknown location');
                              int price = int.tryParse(data['Washer_price']?.toString() ?? '40') ?? 40;
                              Timestamp? finishTimestamp = data['Washer_finish_time'];

                              return Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                child: InkWell(
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => WashScreen(
                                          washerId: washerId,
                                          dormitoryId: dormId, 
                                          washerName: washerName,
                                          location: location,
                                          price: price,
                                          initialStatus: 'busy',
                                          initialFinishTime: finishTimestamp, 
                                        ),
                                      ),
                                    );
                                  },
                                  borderRadius: BorderRadius.circular(32),
                                  child: Container(
                                    width: 310,
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [AppConstants.primaryColor, Color(0xFF0EA5E9)], 
                                        begin: Alignment.topLeft, 
                                        end: Alignment.bottomRight
                                      ),
                                      borderRadius: BorderRadius.circular(32),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppConstants.primaryColor.withOpacity(0.4), 
                                          blurRadius: 20, 
                                          offset: const Offset(0, 10)
                                        )
                                      ],
                                    ),
                                    child: Stack(
                                      children: [
                                        // 🎨 Background Decorative Circles
                                        Positioned(
                                          right: -20, top: -20,
                                          child: CircleAvatar(radius: 60, backgroundColor: Colors.white.withOpacity(0.08)),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.all(24),
                                          child: Row(
                                            children: [
                                              // 🌀 Washing Icon with spinning-like feel
                                              Container(
                                                padding: const EdgeInsets.all(16),
                                                decoration: BoxDecoration(
                                                  color: Colors.white.withOpacity(0.2),
                                                  shape: BoxShape.circle,
                                                  border: Border.all(color: Colors.white.withOpacity(0.3), width: 1),
                                                ),
                                                child: const Icon(Icons.sync_rounded, color: Colors.white, size: 36),
                                              ),
                                              const SizedBox(width: 20),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  mainAxisAlignment: MainAxisAlignment.center,
                                                  children: [
                                                    Text(
                                                      washerName, 
                                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18, letterSpacing: -0.5)
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Row(
                                                      children: [
                                                        Icon(Icons.location_on_rounded, color: Colors.white.withOpacity(0.8), size: 12),
                                                        const SizedBox(width: 4),
                                                        Expanded(
                                                          child: Text(
                                                            location, 
                                                            style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 12, fontWeight: FontWeight.w500),
                                                            maxLines: 1,
                                                            overflow: TextOverflow.ellipsis,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 8),
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                      decoration: BoxDecoration(
                                                        color: Colors.black.withOpacity(0.1),
                                                        borderRadius: BorderRadius.circular(8),
                                                      ),
                                                      child: Text(
                                                        appProvider.translate('กำลังทำงาน', 'In Progress'), 
                                                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5)
                                                      ),
                                                    ),
                                                    const SizedBox(height: 8),
                                                    if (finishTimestamp != null)
                                                      LiveCountdownText(finishTimestamp: finishTimestamp, appProvider: appProvider)
                                                    else
                                                      const Text('00:00', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 32)),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              SliverToBoxAdapter(child: _buildDormListHeader(appProvider)),
              _buildDormList(appProvider),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const CustomNavbar(selectedIndex: 0),
    );
  }

  Widget _buildHeader(AppProvider appProvider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(25, 20, 25, 15),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const ProfileScreen())),
            child: StreamBuilder<DocumentSnapshot>(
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
          ),
          const SizedBox(width: 15),
          Expanded(
            child: GestureDetector(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const ProfileScreen())),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StreamBuilder<DocumentSnapshot>(
                    stream: FirebaseFirestore.instance.collection(AppConstants.colUser).doc(currentUser?.uid).snapshots(),
                    builder: (context, snapshot) {
                      String userName = appProvider.translate('กำลังโหลด...', 'Loading...');
                      if (snapshot.hasData && snapshot.data!.exists) {
                        var data = snapshot.data!.data() as Map<String, dynamic>;
                        userName = data['User_name'] ?? appProvider.translate('ผู้ใช้ทั่วไป', 'General User');
                      }
                      return Text(
                        userName, 
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Theme.of(context).textTheme.bodyLarge?.color),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4))],
            ),
            child: Stack(
              children: [
                IconButton(
                  icon: Icon(Icons.notifications_outlined, color: Theme.of(context).iconTheme.color),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const NotificationListScreen()),
                    );
                  },
                ),
                StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection(AppConstants.colUser)
                      .doc(currentUser?.uid)
                      .collection(AppConstants.colNotification)
                      .where('is_unread', isEqualTo: true)
                      .limit(1)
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

  Widget _buildWalletCard(AppProvider appProvider) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 25.0, vertical: 10),
      padding: const EdgeInsets.all(25.0),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppConstants.primaryColor, const Color(0xFF10B981)], // Cyan to Emerald
          begin: Alignment.topLeft, 
          end: Alignment.bottomRight
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppConstants.primaryColor.withOpacity(0.3), 
            blurRadius: 20, 
            offset: const Offset(0, 10)
          )
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                appProvider.translate('ยอดเงินคงเหลือ', 'Remaining Balance'), 
                style: const TextStyle(fontSize: 14, color: Colors.white70, fontWeight: FontWeight.w500)
              ),
              const SizedBox(height: 8),
              StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance.collection(AppConstants.colUser).doc(currentUser?.uid).snapshots(),
                builder: (context, snapshot) {
                  String balance = '0';
                  if (snapshot.hasData && snapshot.data!.exists) {
                    var data = snapshot.data!.data() as Map<String, dynamic>;
                    balance = data['User_balance']?.toString() ?? '0';
                  }
                  return Text(
                    '฿ $balance', 
                    style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: 1)
                  );
                },
              ),
            ],
          ),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const TopupScreen())),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Text(
                  appProvider.translate('+ เติมเงิน', '+ Top-up'), 
                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppConstants.primaryColor)
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDormListHeader(AppProvider appProvider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(25, 25, 25, 15),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            appProvider.translate('เลือกหอพัก', 'Select Dormitory'), 
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, letterSpacing: -0.5)
          ),
          Row(
            children: [
              TextButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => AllDormitoriesScreen(currentPosition: _currentPosition),
                    ),
                  );
                },
                child: Text(
                  appProvider.translate('ดูทั้งหมด', 'See All'),
                  style: const TextStyle(
                    color: AppConstants.primaryColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (_currentPosition == null)
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              else
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppConstants.primaryColor.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.my_location, color: AppConstants.primaryColor, size: 18),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDormList(AppProvider appProvider) {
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
                  Icon(Icons.domain_disabled, size: 64, color: Colors.grey.shade300),
                  const SizedBox(height: 16),
                  Text(appProvider.translate('ไม่มีข้อมูลหอพักในขณะนี้', 'No dormitory data'), style: const TextStyle(color: Colors.grey, fontSize: 16)),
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
          padding: const EdgeInsets.symmetric(horizontal: 25.0, vertical: 10),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                var dormData = dorms[index].data() as Map<String, dynamic>;
                String dormName = dormData['Dormitory_name'] ?? appProvider.translate('ไม่ระบุ', 'Unknown');
                String imageUrl = dormData['Dormitory_image_url'] ?? '';
                double lat = double.tryParse(dormData['Dormitory_lat']?.toString() ?? '0') ?? 0;
                double lng = double.tryParse(dormData['Dormitory_lng']?.toString() ?? '0') ?? 0;

                String distanceText = '';
                if (_currentPosition != null && lat != 0 && lng != 0) {
                  double straightLineDistance = Geolocator.distanceBetween(_currentPosition!.latitude, _currentPosition!.longitude, lat, lng);
                  double estimatedTravelDistance = straightLineDistance * 1.3; 
                  distanceText = appProvider.translate(
                    'ประมาณ ${(estimatedTravelDistance / 1000).toStringAsFixed(1)} กม.',
                    'About ${(estimatedTravelDistance / 1000).toStringAsFixed(1)} km'
                  ); 
                }

                // แก้ไขตั้งแต่ตรงนี้ครับ
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: InkWell(
                    onTap: () => Navigator.push(
                      context, 
                      MaterialPageRoute(builder: (context) => DormitoryDetailScreen(
                        dormName: dormName, 
                        dormId: dorms[index].id, 
                        lat: lat, 
                        lng: lng,
                        imageUrl: imageUrl,
                      ))
                    ),
                    child: Container(
                      padding: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: Colors.grey.shade200)), // เส้นคั่นบางๆ
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 🌟 ฝั่งซ้าย: รูปภาพหอพัก
                          Hero(
                            tag: 'dorm_image_${dorms[index].id}',
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                width: 110,
                                height: 110,
                                color: Colors.grey.shade100,
                                child: imageUrl.isNotEmpty
                                    ? CachedNetworkImage(
                                        imageUrl: imageUrl,
                                        fit: BoxFit.cover,
                                        placeholder: (context, url) => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                                        errorWidget: (context, url, error) => const Icon(Icons.domain, size: 40, color: Colors.grey),
                                      )
                                    : const Icon(Icons.domain, size: 40, color: Colors.grey),
                              ),
                            ),
                          ),
                          
                          const SizedBox(width: 16), // ระยะห่างระหว่างรูปกับข้อความ

                          // 🌟 ฝั่งขวา: รายละเอียดข้อความ
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 4),
                                // ชื่อหอพัก
                                Text(
                                  dormName, 
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold, 
                                    fontSize: 17, 
                                    letterSpacing: -0.5
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 12),
                                // ระยะทาง
                                if (distanceText.isNotEmpty)
                                  Row(
                                    children: [
                                      Icon(Icons.location_on_rounded, size: 14, color: AppConstants.primaryColor),
                                      const SizedBox(width: 4),
                                      Text(
                                        distanceText, 
                                        style: TextStyle(
                                          color: Colors.grey.shade600, 
                                          fontSize: 13, 
                                          fontWeight: FontWeight.w500
                                        )
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                          
                          // ไอคอนจุด 3 จุด (Optional: ถ้าไม่ชอบเอาออกได้ครับ)
                          
                        ],
                      ),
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
