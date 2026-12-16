import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart'; 
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'dormitory_detail_screen.dart';
import 'dorm_location.dart';
import 'topup_screen.dart';
import 'navbar.dart'; 
import 'notification_list_screen.dart';
import 'profile_screen.dart';
import 'constants.dart';
import 'dorm_booking_ui.dart';
import 'ui_kit.dart';
import 'app_provider.dart';
import 'wash_screen.dart';
import 'history_screens.dart';
import 'all_dormitories_screen.dart';
import 'animations.dart';
import 'app_drawer.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final User? currentUser = FirebaseAuth.instance.currentUser;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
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
      key: _scaffoldKey,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      drawer: const AppDrawer(),
      drawerScrimColor: Colors.black.withValues(alpha: 0.35),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _onRefresh,
          color: AppConstants.primaryTextOf(context),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: _buildHeader(appProvider)
                    .animate()
                    .fadeIn(duration: 400.ms),
              ),
              SliverToBoxAdapter(
                child: _buildWalletCard(appProvider)
                    .animate()
                    .fadeIn(duration: 400.ms, delay: 100.ms)
                    .slideY(begin: 0.05, end: 0, curve: Curves.easeOutCubic),
              ),
              _buildInProgressSection(appProvider),
              // 🎟️ คิวของฉัน (ทุกเครื่องที่จองไว้)
              const SliverToBoxAdapter(child: MyQueuesSection()),
              SliverToBoxAdapter(
                child: _buildDormListHeader(appProvider)
                    .animate()
                    .fadeIn(duration: 400.ms, delay: 200.ms),
              ),
              _buildDormList(appProvider),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const CustomNavbar(selectedIndex: 0),
    );
  }

  Widget _buildSectionTitle(String title, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.2,
                color: Theme.of(context).textTheme.bodyLarge?.color,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  Widget _buildInProgressSection(AppProvider appProvider) {
    return SliverToBoxAdapter(
      child: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection(AppConstants.colWasher)
            // กรองสถานะในแอป (Washer_status อาจเป็น 1 / "1" / "busy" ช่วงย้ายข้อมูล) — query ฟิลด์เดียว ไม่ต้องสร้าง index
            .where('Current_User_ID', isEqualTo: currentUser?.uid)
            .snapshots(),
        builder: (context, snapshot) {
          final activeMachines = (snapshot.data?.docs ?? const [])
              .where((d) => AppConstants.washerStatusOf((d.data() as Map<String, dynamic>?)?['Washer_status']) == AppConstants.washerBusy)
              .toList();
          if (activeMachines.isEmpty) {
            return const SizedBox.shrink();
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle(appProvider.translate('กำลังดำเนินการ', 'In Progress')),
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
                  String washerTypeId = (data['Washer_Type_ID'] as String?) ?? '';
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

                  final cardColor = isOffline ? AppConstants.offlineColor : AppConstants.primaryOf(context);

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: PressableScale(
                      pressedScale: 0.98,
                      child: Material(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              smoothRoute(
                                WashScreen(
                                  washerId: washerId,
                                  dormitoryId: dormId,
                                  washerName: washerName,
                                  location: location,
                                  price: price,
                                  initialStatus: AppConstants.washerBusy,
                                  initialFinishTime: finishTimestamp,
                                ),
                              ),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    _buildWasherIcon(isOffline),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: FutureBuilder<DocumentSnapshot>(
                                        future: FirebaseFirestore.instance.collection(AppConstants.colDormitory).doc(dormId).get(),
                                        builder: (context, dormSnap) {
                                          String displayDormName = appProvider.translate('กำลังโหลด...', 'Loading...');
                                          if (dormSnap.hasData && dormSnap.data!.exists) {
                                            var dormData = dormSnap.data!.data() as Map<String, dynamic>;
                                            displayDormName = dormData['Dormitory_name'] ?? appProvider.translate('ไม่ระบุหอพัก', 'Unknown Dorm');
                                          }
                                          return Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '$washerName · $displayDormName',
                                                style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 2),
                                              FutureBuilder<DocumentSnapshot?>(
                                                future: washerTypeId.isNotEmpty
                                                    ? FirebaseFirestore.instance
                                                        .collection(AppConstants.colWasherType)
                                                        .doc(washerTypeId)
                                                        .get()
                                                    : Future<DocumentSnapshot?>.value(null),
                                                builder: (context, typeSnap) {
                                                  String maxLoad = '10';
                                                  if (typeSnap.hasData && typeSnap.data?.exists == true) {
                                                    maxLoad = ((typeSnap.data!.data() as Map<String, dynamic>)['Capacity_kg'])?.toString() ?? '10';
                                                  }
                                                  return Text(
                                                    isOffline
                                                        ? appProvider.translate('ขาดการเชื่อมต่อ', 'Offline')
                                                        : '$location · $maxLoad kg',
                                                    style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12.5),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  );
                                                },
                                              ),
                                            ],
                                          );
                                        },
                                      ),
                                    ),
                                    if (!isOffline)
                                      _buildTimerBadge(finishTimestamp, appProvider, washerId, washerName, data['Current_User_ID']),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                if (finishTimestamp != null && !isOffline)
                                  LiveWashingProgress(
                                    finishTimestamp: finishTimestamp,
                                    durationMinutes: washerDuration,
                                  )
                                else
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: LinearProgressIndicator(
                                      value: 0.0,
                                      minHeight: 8,
                                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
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

  Widget _buildWasherIcon(bool isOffline) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        isOffline ? Icons.cloud_off_rounded : Icons.local_laundry_service_outlined,
        color: Colors.white,
        size: 22,
      ),
    );
  }

  Widget _buildTimerBadge(Timestamp? finishTimestamp, AppProvider appProvider, String washerId, String washerName, String? userId) {
    const style = TextStyle(
      color: Colors.white,
      fontSize: 20,
      fontWeight: FontWeight.w600,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: finishTimestamp != null
          ? LiveCountdownText(
              finishTimestamp: finishTimestamp,
              appProvider: appProvider,
              style: style,
              washerId: washerId,
              washerName: washerName,
              userId: userId,
            )
          : const Text('00:00', style: style),
    );
  }

  Widget _buildHeader(AppProvider appProvider) {
    void openProfile() => Navigator.push(context, smoothRoute(const ProfileScreen()));

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Row(
        children: [
          PressableScale(
            pressedScale: 0.9,
            child: GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              _scaffoldKey.currentState?.openDrawer();
            },
            child: StreamBuilder<DocumentSnapshot>(
              stream: FirebaseFirestore.instance.collection(AppConstants.colUser).doc(currentUser?.uid).snapshots(),
              builder: (context, snapshot) {
                String? imageUrl;
                if (snapshot.hasData && snapshot.data!.exists) {
                  imageUrl = (snapshot.data!.data() as Map<String, dynamic>)['User_image_url'];
                }
                return CircleAvatar(
                  radius: 22,
                  backgroundColor: AppConstants.primaryTextOf(context).withValues(alpha: 0.12),
                  backgroundImage: imageUrl != null ? CachedNetworkImageProvider(imageUrl) : null,
                  child: imageUrl == null ? Icon(Icons.person_outline_rounded, color: AppConstants.primaryTextOf(context)) : null,
                );
              },
            ),
          ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              onTap: openProfile,
              behavior: HitTestBehavior.opaque,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    appProvider.translate('สวัสดี', 'Hello'),
                    style: TextStyle(fontSize: 13, color: Theme.of(context).hintColor),
                  ),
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
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Theme.of(context).textTheme.bodyLarge?.color),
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
    return PressableScale(
      pressedScale: 0.9,
      child: Material(
        color: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
          side: BorderSide(color: AppConstants.borderOf(context)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.push(context, smoothRoute(const NotificationListScreen())),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(Icons.notifications_none_rounded, color: Theme.of(context).iconTheme.color, size: 22),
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
                        right: 11,
                        top: 11,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: AppConstants.errorColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: Theme.of(context).cardColor, width: 1.5),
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
        ),
      ),
    );
  }

  Widget _buildWalletCard(AppProvider appProvider) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
      decoration: BoxDecoration(
        color: isDark ? AppConstants.darkSurfaceColor : AppConstants.primaryColor,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: isDark ? Border.all(color: AppConstants.borderDark) : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appProvider.translate('ยอดเงินคงเหลือ', 'Remaining Balance'),
                  style: TextStyle(fontSize: 13, color: Colors.white.withValues(alpha: 0.6)),
                ),
                const SizedBox(height: 4),
                StreamBuilder<DocumentSnapshot>(
                  stream: FirebaseFirestore.instance.collection(AppConstants.colUser).doc(currentUser?.uid).snapshots(),
                  builder: (context, snapshot) {
                    String balance = '0';
                    if (snapshot.hasData && snapshot.data!.exists) {
                      var data = snapshot.data!.data() as Map<String, dynamic>;
                      balance = data['User_balance']?.toString() ?? '0';
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '฿',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: Colors.white.withValues(alpha: 0.6)),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          balance,
                          style: const TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            letterSpacing: -0.5,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          PressableScale(
            pressedScale: 0.92,
            child: Material(
              color: Colors.white, // การ์ดพื้นสี → ปุ่มขาว ตัวอักษร accent (7.0:1) ให้เห็นชัดทั้งโหมดสว่าง/มืด
              borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
              child: InkWell(
                onTap: () => Navigator.push(context, smoothRoute(const TopupScreen())),
                borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.add_rounded, size: 18, color: AppConstants.accentColor),
                      const SizedBox(width: 4),
                      Text(
                        appProvider.translate('เติมเงิน', 'Top-up'),
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: AppConstants.accentColor),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDormListHeader(AppProvider appProvider) {
    return _buildSectionTitle(
      appProvider.translate('เลือกหอพัก', 'Select Dormitory'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_currentPosition == null)
            const Padding(
              padding: EdgeInsets.only(right: 4),
              child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.5)),
            ),
          PressableScale(
            pressedScale: 0.92,
            child: TextButton(
              onPressed: () {
                Navigator.push(context, smoothRoute(AllDormitoriesScreen(currentPosition: _currentPosition)));
              },
              style: TextButton.styleFrom(
                foregroundColor: AppConstants.primaryTextOf(context),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                textStyle: const TextStyle(fontFamily: AppConstants.fontFamily, fontSize: 14, fontWeight: FontWeight.w600),
              ),
              child: Text(appProvider.translate('ดูทั้งหมด', 'See All')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDormList(AppProvider appProvider) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection(AppConstants.colDormitory).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: StateView.error(
              title: appProvider.translate('โหลดข้อมูลหอพักไม่สำเร็จ', 'Could not load dormitories'),
              message: appProvider.translate('ตรวจสอบอินเทอร์เน็ตแล้วลองใหม่อีกครั้ง', 'Check your connection and try again'),
              retryLabel: appProvider.translate('ลองใหม่', 'Retry'),
              onRetry: () => setState(() {}),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SliverSkeletonList(item: DormRowSkeleton(), count: 4);
        }

        var dorms = snapshot.data?.docs.toList() ?? [];
        if (dorms.isEmpty) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: StateView(
              icon: Icons.domain_disabled_rounded,
              title: appProvider.translate('ยังไม่มีหอพักในระบบ', 'No dormitories yet'),
              message: appProvider.translate('หอพักที่เปิดให้บริการจะแสดงที่นี่', 'Dormitories using the service will appear here'),
            ),
          );
        }

        if (_currentPosition != null) {
          dorms.sort((a, b) {
            var dataA = a.data() as Map<String, dynamic>;
            var dataB = b.data() as Map<String, dynamic>;
            final locA = DormLocation.fromDoc(dataA);
            final locB = DormLocation.fromDoc(dataB);
            double latA = locA.lat;
            double lngA = locA.lng;
            double latB = locB.lat;
            double lngB = locB.lng;
            double distA = Geolocator.distanceBetween(_currentPosition!.latitude, _currentPosition!.longitude, latA, lngA);
            double distB = Geolocator.distanceBetween(_currentPosition!.latitude, _currentPosition!.longitude, latB, lngB);
            return distA.compareTo(distB);
          });
        }

        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                var dormData = dorms[index].data() as Map<String, dynamic>;
                String dormName = dormData['Dormitory_name'] ?? appProvider.translate('ไม่ระบุ', 'Unknown');
                String dormAddress = dormData['Dormitory_address'] ?? appProvider.translate('ไม่มีข้อมูลที่อยู่', 'No address info');
                String imageUrl = dormData['Dormitory_image_url'] ?? '';
                final dormLoc = DormLocation.fromDoc(dormData);
                double lat = dormLoc.lat;
                double lng = dormLoc.lng;

                String distanceText = '';
                if (_currentPosition != null && lat != 0 && lng != 0) {
                  double dist = Geolocator.distanceBetween(_currentPosition!.latitude, _currentPosition!.longitude, lat, lng) * 1.3;
                  distanceText = appProvider.translate('${(dist / 1000).toStringAsFixed(1)} กม.', '${(dist / 1000).toStringAsFixed(1)} km');
                }

                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: PressableScale(
                    pressedScale: 0.98,
                    child: Material(
                      color: Theme.of(context).cardColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
                        side: BorderSide(color: AppConstants.borderOf(context)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => Navigator.push(context, smoothRoute(DormitoryDetailScreen(
                          dormName: dormName, dormId: dorms[index].id, lat: lat, lng: lng, imageUrl: imageUrl,
                        ))),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            children: [
                              Hero(
                                tag: 'dorm_image_${dorms[index].id}',
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    width: 72, height: 72, color: Theme.of(context).dividerColor.withValues(alpha: 0.4),
                                    child: imageUrl.isNotEmpty
                                        ? CachedNetworkImage(imageUrl: imageUrl, fit: BoxFit.cover)
                                        : Icon(Icons.domain, size: 28, color: Theme.of(context).hintColor),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      dormName,
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      dormAddress,
                                      style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (distanceText.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        distanceText,
                                        style: TextStyle(color: AppConstants.primaryTextOf(context), fontSize: 12.5, fontWeight: FontWeight.w600),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right_rounded, color: Theme.of(context).hintColor.withValues(alpha: 0.6)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ).animate().fadeIn(duration: 400.ms, delay: (300 + (index.clamp(0, 8) * 60)).ms).slideY(begin: 0.1, end: 0, curve: Curves.easeOutCubic),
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
