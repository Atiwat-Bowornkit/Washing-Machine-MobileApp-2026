import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart'; 
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'package:flutter_animate/flutter_animate.dart';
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
    LocationSettings locationSettings = const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10,
    );
    Position position = await Geolocator.getCurrentPosition(locationSettings: locationSettings);
    if (mounted) setState(() => _currentPosition = position);
  }

  Future<void> _onRefresh() async {
    await _getUserLocation();
    await Future.delayed(const Duration(milliseconds: 500));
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
              SliverToBoxAdapter(
                child: _buildHeader(appProvider)
                    .animate()
                    .fadeIn(duration: 600.ms)
                    .slideY(begin: -0.2, end: 0, curve: Curves.easeOutQuad),
              ),
              SliverToBoxAdapter(
                child: _buildWalletCard(appProvider)
                    .animate()
                    .fadeIn(duration: 600.ms, delay: 200.ms)
                    .slideY(begin: 0.1, end: 0, curve: Curves.easeOutQuad),
              ),
              _buildInProgressSection(appProvider),
              SliverToBoxAdapter(
                child: _buildDormListHeader(appProvider)
                    .animate()
                    .fadeIn(duration: 600.ms, delay: 400.ms),
              ),
              _buildDormList(appProvider),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const CustomNavbar(selectedIndex: 0),
    );
  }

  Widget _buildInProgressSection(AppProvider appProvider) {
    return SliverToBoxAdapter(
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
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: activeMachines.length,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemBuilder: (context, index) {
                  var data = activeMachines[index].data() as Map<String, dynamic>;
                  String washerId = activeMachines[index].id;
                  String dormId = data['Dormitory_ID'] ?? ''; 
                  String washerName = data['Washer_name'] ?? 'Machine';
                  String location = data['Washer_location'] ?? appProvider.translate('ไม่ระบุตำแหน่ง', 'Unknown location');
                  String maxLoad = data['Washer_maxload']?.toString() ?? '10';
                  int price = int.tryParse(data['Washer_price']?.toString() ?? '40') ?? 40;
                  Timestamp? finishTimestamp = data['Washer_finish_time'];
                  var washerDuration = data['Washer_duration'] ?? 30;
                  Timestamp? lastSeen = data['Washer_last_seen'];

                  // 🚀 OFFLINE DETECTION
                  bool isOffline = false;
                  if (lastSeen != null) {
                    final diff = DateTime.now().difference(lastSeen.toDate());
                    if (diff.inMinutes >= AppConstants.offlineThresholdMinutes) {
                      isOffline = true;
                    }
                  }

                  bool isDark = Theme.of(context).brightness == Brightness.dark;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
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
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isOffline 
                              ? AppConstants.offlineColor 
                              : (isDark ? const Color(0xFF075985) : const Color(0xFF0EA5E9)), 
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: (isOffline 
                                  ? AppConstants.offlineColor 
                                  : (isDark ? Colors.black : const Color(0xFF0EA5E9))).withOpacity(isDark ? 0.4 : 0.3),
                              blurRadius: 12,
                              offset: const Offset(0, 6),
                            )
                          ],
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Stack(
                              children: [
                                _buildWasherIcon(),
                                if (isOffline)
                                  Positioned(
                                    right: 0,
                                    bottom: 0,
                                    child: Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: const BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.cloud_off_rounded, size: 10, color: AppConstants.offlineColor),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: FutureBuilder<DocumentSnapshot>(
                                          future: FirebaseFirestore.instance.collection(AppConstants.colDormitory).doc(dormId).get(),
                                          builder: (context, dormSnap) {
                                            String displayDormName = appProvider.translate('กำลังโหลด...', 'Loading...');
                                            if (dormSnap.hasData && dormSnap.data!.exists) {
                                              var dormData = dormSnap.data!.data() as Map<String, dynamic>;
                                              displayDormName = dormData['Dromitory_name'] ?? dormData['Dormitory_name'] ?? appProvider.translate('ไม่ระบุหอพัก', 'Unknown Dorm');
                                            }
                                            return Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        displayDormName,
                                                        style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    ),
                                                    if (isOffline)
                                                      Container(
                                                        margin: const EdgeInsets.only(left: 8),
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                        decoration: BoxDecoration(
                                                          color: Colors.white24,
                                                          borderRadius: BorderRadius.circular(6),
                                                        ),
                                                        child: Text(
                                                          appProvider.translate('ออฟไลน์', 'OFFLINE'),
                                                          style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  washerName,
                                                  style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w500),
                                                ),
                                                const SizedBox(height: 6),
                                                Row(
                                                  children: [
                                                    const Icon(Icons.location_on, color: Colors.white60, size: 12),
                                                    const SizedBox(width: 4),
                                                    Expanded(
                                                      child: Text(
                                                        '$location • $maxLoad kg',
                                                        style: const TextStyle(color: Colors.white60, fontSize: 11),
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            );
                                          }
                                        ),
                                      ),
                                      if (!isOffline)
                                        _buildTimerBadge(finishTimestamp, appProvider, washerId, washerName, data['Current_User_ID']),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  if (finishTimestamp != null && !isOffline)
                                    LiveWashingProgress(
                                      finishTimestamp: finishTimestamp, 
                                      durationMinutes: washerDuration,
                                    )
                                  else
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: LinearProgressIndicator(
                                        value: isOffline ? 0.0 : 0.0,
                                        minHeight: 8,
                                        backgroundColor: Colors.white24,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ).animate(onPlay: (controller) => controller.repeat()).shimmer(duration: 2500.ms, color: Colors.white.withOpacity(0.15)),
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildWasherIcon() {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 45,
      height: 60,
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withOpacity(0.1) : const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        children: [
          Container(
            height: 10,
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withOpacity(0.05) : const Color(0xFFCBD5E1),
              borderRadius: BorderRadius.vertical(top: Radius.circular(6)),
            ),
          ),
          Expanded(
            child: Center(
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark ? Colors.white.withOpacity(0.2) : const Color(0xFFDBEAFE),
                  border: Border.all(color: isDark ? Colors.white38 : const Color(0xFF94A3B8), width: 2),
                ),
              ),
            ),
          ),
          Container(
            height: 10,
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withOpacity(0.15) : const Color(0xFF94A3B8),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(6)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimerBadge(Timestamp? finishTimestamp, AppProvider appProvider, String washerId, String washerName, String? userId) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: isDark ? Colors.white.withOpacity(0.2) : const Color(0xFFE0F2FE),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.water_drop_outlined, color: isDark ? Colors.white : const Color(0xFF0284C7), size: 16),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white24),
          ),
          child: Row(
            children: [
              const Icon(Icons.hourglass_empty, color: Colors.white, size: 14),
              const SizedBox(width: 6),
              if (finishTimestamp != null)
                LiveCountdownText(
                  finishTimestamp: finishTimestamp,
                  appProvider: appProvider,
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                  washerId: washerId,
                  washerName: washerName,
                  userId: userId,
                )
              else
                const Text('00:00', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold, letterSpacing: 1)),
            ],
          ),
        ),
      ],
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
                    backgroundColor: Theme.of(context).cardColor,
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
          _buildNotificationButton(),
        ],
      ),
    );
  }

  Widget _buildNotificationButton() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).brightness == Brightness.dark ? Colors.black26 : Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4)
          )
        ],
      ),
      child: Stack(
        children: [
          IconButton(
            icon: Icon(Icons.notifications_outlined, color: Theme.of(context).iconTheme.color),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const NotificationListScreen())),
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
                      border: Border.all(color: Theme.of(context).cardColor, width: 2),
                    ),
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildWalletCard(AppProvider appProvider) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 25.0, vertical: 10),
      padding: const EdgeInsets.all(25.0),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppConstants.primaryColor, const Color(0xFF10B981)], 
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
            color: isDark ? Colors.white.withOpacity(0.15) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const TopupScreen())),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Text(
                  appProvider.translate('+ เติมเงิน', '+ Top-up'), 
                  style: TextStyle(
                    fontWeight: FontWeight.bold, 
                    color: isDark ? Colors.white : AppConstants.primaryColor
                  )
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
                  Navigator.push(context, MaterialPageRoute(builder: (context) => AllDormitoriesScreen(currentPosition: _currentPosition)));
                },
                child: Text(
                  appProvider.translate('ดูทั้งหมด', 'See All'),
                  style: const TextStyle(color: AppConstants.primaryColor, fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
              const SizedBox(width: 8),
              if (_currentPosition == null)
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              else
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: AppConstants.primaryColor.withOpacity(0.1), shape: BoxShape.circle),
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
                String dormAddress = dormData['Dormitory_address'] ?? appProvider.translate('ไม่มีข้อมูลที่อยู่', 'No address info');
                String imageUrl = dormData['Dormitory_image_url'] ?? '';
                double lat = double.tryParse(dormData['Dormitory_lat']?.toString() ?? '0') ?? 0;
                double lng = double.tryParse(dormData['Dormitory_lng']?.toString() ?? '0') ?? 0;

                String distanceText = '';
                if (_currentPosition != null && lat != 0 && lng != 0) {
                  double dist = Geolocator.distanceBetween(_currentPosition!.latitude, _currentPosition!.longitude, lat, lng) * 1.3;
                  distanceText = appProvider.translate('ประมาณ ${(dist / 1000).toStringAsFixed(1)} กม.', 'About ${(dist / 1000).toStringAsFixed(1)} km'); 
                }

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: InkWell(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => DormitoryDetailScreen(
                      dormName: dormName, dormId: dorms[index].id, lat: lat, lng: lng, imageUrl: imageUrl,
                    ))),
                    child: Container(
                      padding: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor))),
                      child: Row(
                        children: [
                          Hero(
                            tag: 'dorm_image_${dorms[index].id}',
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                width: 110, height: 110, color: Theme.of(context).cardColor,
                                child: imageUrl.isNotEmpty
                                    ? CachedNetworkImage(imageUrl: imageUrl, fit: BoxFit.cover)
                                    : Icon(Icons.domain, size: 40, color: Theme.of(context).iconTheme.color?.withOpacity(0.5)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(dormName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17), maxLines: 2),
                                const SizedBox(height: 4),
                                Text(
                                  dormAddress, 
                                  style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 12),
                                if (distanceText.isNotEmpty)
                                  Row(
                                    children: [
                                      Icon(Icons.location_on_rounded, size: 14, color: AppConstants.primaryColor),
                                      const SizedBox(width: 4),
                                      Text(distanceText, style: TextStyle(color: Theme.of(context).textTheme.bodySmall?.color, fontSize: 13, fontWeight: FontWeight.w500)),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ).animate().fadeIn(duration: 500.ms, delay: (400 + (index * 100)).ms).slideX(begin: 0.1, end: 0, curve: Curves.easeOutQuad),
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
