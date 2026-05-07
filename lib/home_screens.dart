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
import 'constants.dart';
import 'app_provider.dart';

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
              Text(appProvider.translate('ยอดเงินคงเหลือ', 'Remaining Balance'), style: const TextStyle(fontSize: 14, color: Colors.white70)),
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
            child: Text(appProvider.translate('+ เติมเงิน', '+ Top-up'), style: const TextStyle(fontWeight: FontWeight.bold)),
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
          Text(appProvider.translate('เลือกหอพัก', 'Select Dormitory'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          if (_currentPosition == null)
            const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
          else
            const Icon(Icons.my_location, color: AppConstants.primaryColor, size: 20),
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
                  Icon(Icons.domain_disabled, size: 64, color: Colors.grey.shade400),
                  const SizedBox(height: 16),
                  Text(appProvider.translate('ไม่มีข้อมูลหอพักในขณะนี้', 'No dormitory data at the moment'), style: const TextStyle(color: Colors.grey, fontSize: 16)),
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
                String dormName = dormData['Dormitory_name'] ?? appProvider.translate('ไม่ระบุ', 'Unknown');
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

                return InkWell(
                  onTap: () => Navigator.push(
                    context, 
                    MaterialPageRoute(builder: (context) => DormitoryDetailScreen(
                      dormName: dormName, 
                      dormId: dorms[index].id, 
                      lat: lat, 
                      lng: lng
                    ))
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: Colors.grey.shade200)), // เส้นคั่นบางๆ ด้านล่าง
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 🌟 ฝั่งซ้าย: รูปภาพหอพักแบบคลีนๆ
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            width: 110,
                            height: 110,
                            color: Colors.blue.withOpacity(0.05),
                            child: dormData['Dormitory_image_url'] != null
                                ? CachedNetworkImage(
                                    imageUrl: dormData['Dormitory_image_url'],
                                    fit: BoxFit.cover,
                                    placeholder: (context, url) => Container(
                                      color: Colors.grey.shade100,
                                      child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                                    ),
                                    errorWidget: (context, url, error) => Container(
                                      color: Colors.grey.shade100,
                                      child: const Icon(Icons.domain, size: 40, color: Colors.grey),
                                    ),
                                  )
                                : Container(
                                    color: Colors.grey.shade100,
                                    child: const Icon(Icons.domain, size: 40, color: Colors.grey),
                                  ),
                          ),
                        ),
                        
                        const SizedBox(width: 12), // ระยะห่างระหว่างรูปกับข้อความ

                        // 🌟 ฝั่งขวา: รายละเอียด (ชื่อ และ ระยะทาง)
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // ชื่อหอพัก + ไอคอน 3 จุด
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      dormName, 
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const Icon(Icons.more_vert, size: 20, color: Colors.grey),
                                ],
                              ),
                              const SizedBox(height: 8),

                              // ระยะทาง
                              Row(
                                children: [
                                  const Icon(Icons.location_on, size: 14, color: Colors.grey),
                                  const SizedBox(width: 4),
                                  Text(
                                    distanceText.isNotEmpty ? distanceText : 'กำลังคำนวณระยะทาง...', 
                                    style: TextStyle(color: Colors.grey.shade700, fontSize: 13)
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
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
