import 'dart:async';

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
import 'dorm_booking_service.dart';
import 'dorm_status.dart';
import 'topup_screen.dart';
import 'navbar.dart';
import 'notification_list_screen.dart';
import 'constants.dart';
import 'ui_kit.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'wash_screen.dart';
import 'history_screens.dart';
import 'all_dormitories_screen.dart';
import 'animations.dart';
import 'app_drawer.dart';
import 'manual_entry_screen.dart';
import 'my_queues_screen.dart';
import 'report_issue_screen.dart';
import 'sak_art.dart';
import 'step_stack.dart' show formatMmss;

/// 05 · หน้าแรก (แบบ U) — ทักทาย → การ์ดยอดเงิน → การ์ดปุ่ม 2×2 → เลือกหอพัก → แถบล่างปุ่มสแกนกลาง
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final User? currentUser = FirebaseAuth.instance.currentUser;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  Position? _currentPosition;

  late final String _uid = currentUser?.uid ?? '';
  late final Stream<DocumentSnapshot> _userStream =
      FirebaseFirestore.instance.collection(AppConstants.colUser).doc(currentUser?.uid).snapshots();
  late final Stream<Map<String, List<Map<String, dynamic>>>> _washersByDorm = DormStatusService.watchWashersByDorm();
  late final Stream<Set<String>> _saved = _uid.isEmpty ? Stream.value(const <String>{}) : SavedDormsService.watch(_uid);
  late final Stream<MyUsage> _usage = _uid.isEmpty ? Stream.value(const MyUsage([])) : MyUsage.watch(_uid);
  int _retry = 0;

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
      backgroundColor: context.sak.background,
      drawer: const AppDrawer(),
      drawerScrimColor: Colors.black.withValues(alpha: 0.35),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _onRefresh,
          color: AppConstants.primaryTextOf(context),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: _buildHeader(appProvider).animate().fadeIn(duration: 400.ms)),
              SliverToBoxAdapter(
                child: _buildWalletCard(appProvider)
                    .animate()
                    .fadeIn(duration: 400.ms, delay: 100.ms)
                    .slideY(begin: 0.05, end: 0, curve: Curves.easeOutCubic),
              ),
              // เครื่องที่กำลังซักอยู่ (แสดงเฉพาะตอนมีรอบที่ทำงาน)
              _buildInProgressSection(appProvider),
              SliverToBoxAdapter(child: _buildShortcutGrid(appProvider).animate().fadeIn(duration: 400.ms, delay: 150.ms)),
              SliverToBoxAdapter(child: _buildDormListHeader(appProvider).animate().fadeIn(duration: 400.ms, delay: 200.ms)),
              _buildDormList(appProvider),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const CustomNavbar(selectedIndex: 0),
    );
  }

  Widget _buildSectionTitle(String title, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: context.sak.ink)),
          ),
          if (trailing != null) trailing,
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

  // ---------------------------------------------------------------
  // หัว: รูปโปรไฟล์ 52 + สวัสดี + ชื่อ + ปุ่มแจ้งเตือน 48
  // ---------------------------------------------------------------
  Widget _buildHeader(AppProvider appProvider) {
    final tk = context.sak;
    return StreamBuilder<DocumentSnapshot>(
      stream: _userStream,
      builder: (context, snapshot) {
        final data = (snapshot.data?.data() as Map<String, dynamic>?) ?? const {};
        final imageUrl = data['User_image_url'] as String?;
        final userName = snapshot.hasData
            ? ((data['User_name'] as String?) ?? appProvider.translate('ผู้ใช้ทั่วไป', 'General User'))
            : appProvider.translate('กำลังโหลด...', 'Loading...');
        final initials = _initials(userName);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Row(
            children: [
              Semantics(
                button: true,
                label: appProvider.translate('เปิดเมนู', 'Open menu'),
                child: PressableScale(
                  pressedScale: 0.9,
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _scaffoldKey.currentState?.openDrawer();
                    },
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.warm,
                        border: Border.all(color: tk.surface, width: 2),
                        boxShadow: [BoxShadow(color: tk.divider, spreadRadius: 1)],
                        image: imageUrl != null && imageUrl.isNotEmpty
                            ? DecorationImage(image: CachedNetworkImageProvider(imageUrl), fit: BoxFit.cover)
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: imageUrl == null || imageUrl.isEmpty
                          ? Text(initials, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.onWarm))
                          : null,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(appProvider.translate('สวัสดี', 'Hello'),
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: tk.text2)),
                    Text(userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: tk.ink)),
                  ],
                ),
              ),
              _buildNotificationButton(appProvider),
            ],
          ),
        );
      },
    );
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    final first = parts.first.characters.first;
    final second = parts.length > 1 ? parts[1].characters.first : '';
    return (first + second).toUpperCase();
  }

  Widget _buildNotificationButton(AppProvider appProvider) {
    final tk = context.sak;
    return PressableScale(
      pressedScale: 0.9,
      child: Semantics(
        button: true,
        label: appProvider.translate('การแจ้งเตือน', 'Notifications'),
        child: Material(
          color: tk.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: tk.divider)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.push(context, smoothRoute(const NotificationListScreen())),
            child: SizedBox(
              width: 48,
              height: 48,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(Icons.notifications_none_rounded, color: tk.ink, size: 22),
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
                          top: 10,
                          child: Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: AppColors.warm,
                              shape: BoxShape.circle,
                              border: Border.all(color: tk.surface, width: 2),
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
      ),
    );
  }

  // ---------------------------------------------------------------
  // การ์ดยอดเงิน (พื้นฟ้า มุม 28) + สถิติเดือนนี้
  // ---------------------------------------------------------------
  Widget _buildWalletCard(AppProvider appProvider) {
    final tk = context.sak;
    final bg = tk.isDark ? AppColors.darkPrimaryCard : AppColors.primary;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(28),
        border: tk.isDark ? Border.all(color: tk.divider) : null,
        boxShadow: tk.isDark ? null : [BoxShadow(color: AppColors.primary.withValues(alpha: 0.25), blurRadius: 28, offset: const Offset(0, 12))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            Positioned(right: -50, top: -60, child: _bubble(180, 0.09)),
            Positioned(left: -40, bottom: -90, child: _bubble(160, 0.07)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(appProvider.translate('ยอดเงินคงเหลือ', 'Balance'),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted)),
                            const SizedBox(height: 2),
                            StreamBuilder<DocumentSnapshot>(
                              stream: _userStream,
                              builder: (context, snapshot) {
                                final data = (snapshot.data?.data() as Map<String, dynamic>?) ?? const {};
                                final balance = (data['User_balance'] as num?) ?? 0;
                                return FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text.rich(
                                    TextSpan(children: [
                                      const TextSpan(text: '฿', style: TextStyle(fontSize: 22, color: AppColors.onPrimaryMuted)),
                                      TextSpan(text: _money(balance)),
                                    ]),
                                    style: const TextStyle(
                                        fontSize: 40, fontWeight: FontWeight.w700, color: Colors.white, height: 1.1, fontFeatures: AppText.tabular),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      PressableScale(
                        pressedScale: 0.92,
                        child: Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            onTap: () => Navigator.push(context, smoothRoute(const TopupScreen())),
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              height: 48,
                              padding: const EdgeInsets.symmetric(horizontal: 18),
                              alignment: Alignment.center,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.add_rounded, size: 18, color: AppColors.ink),
                                  const SizedBox(width: 6),
                                  Text(appProvider.translate('เติมเงิน', 'Top up'),
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.ink)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  StreamBuilder<MyUsage>(
                    stream: _usage,
                    builder: (context, snap) {
                      if (!snap.hasData) return const SizedBox.shrink();
                      final (spent, count) = snap.data!.thisMonth(DateTime.now());
                      return Container(
                        margin: const EdgeInsets.only(top: 14),
                        padding: const EdgeInsets.only(top: 12),
                        decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.18)))),
                        child: DefaultTextStyle.merge(
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted),
                          child: Wrap(
                            spacing: 16,
                            children: [
                              Text.rich(TextSpan(children: [
                                TextSpan(text: appProvider.translate('เดือนนี้ใช้ไป ', 'This month ')),
                                TextSpan(text: '฿${_money(spent)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                              ])),
                              Text.rich(TextSpan(children: [
                                TextSpan(text: appProvider.translate('ซักไป ', 'Washed ')),
                                TextSpan(
                                  text: appProvider.translate('$count ครั้ง', '$count times'),
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                                ),
                              ])),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _bubble(double size, double alpha) => IgnorePointer(
        child: Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: alpha))),
      );

  /// 3599 → "3,599" · 160.5 → "160.50"
  static String _money(num v) {
    final isInt = v == v.roundToDouble();
    final whole = v.truncate().abs().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    final sign = v < 0 ? '-' : '';
    if (isInt) return '$sign$whole';
    final frac = ((v.abs() - v.abs().truncate()) * 100).round().toString().padLeft(2, '0');
    return '$sign$whole.$frac';
  }

  // ---------------------------------------------------------------
  // การ์ดปุ่ม 2×2
  // ---------------------------------------------------------------
  Widget _buildShortcutGrid(AppProvider appProvider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _MyQueueShortcut(uid: _uid, t: appProvider)),
              const SizedBox(width: 10),
              Expanded(
                child: StreamBuilder<Set<String>>(
                  stream: _saved,
                  builder: (context, sSnap) {
                    final saved = sSnap.data ?? const <String>{};
                    return StreamBuilder<Map<String, List<Map<String, dynamic>>>>(
                      stream: _washersByDorm,
                      builder: (context, wSnap) {
                        final now = DateTime.now();
                        final byDorm = wSnap.data ?? const {};
                        final freeDorms = saved.where((id) => DormAvailability.compute(byDorm[id] ?? const [], now).free > 0).length;
                        return _ShortcutTile(
                          art: SakArt.savedBuilding(size: 34),
                          title: appProvider.translate('หอพักที่บันทึก', 'Saved dorms'),
                          subtitle: saved.isEmpty
                              ? appProvider.translate('แตะดาวเพื่อบันทึก', 'Tap a star to save')
                              : appProvider.translate('${saved.length} หอ · ว่าง $freeDorms หอ', '${saved.length} · $freeDorms free'),
                          onTap: () => Navigator.push(
                            context,
                            smoothRoute(AllDormitoriesScreen(currentPosition: _currentPosition, savedOnly: true)),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _ShortcutTile(
                  art: SakArt.tagCode(size: 36),
                  title: appProvider.translate('กรอกรหัสเครื่อง', 'Enter machine code'),
                  subtitle: appProvider.translate('ใช้แทนสแกน QR', 'Instead of scanning QR'),
                  onTap: () => Navigator.push(context, smoothRoute(const ManualEntryScreen())),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ShortcutTile(
                  art: SakArt.washer(size: 30, badge: '!', badgeColor: AppColors.danger, badgeTextColor: Colors.white),
                  title: appProvider.translate('แจ้งปัญหา', 'Report a problem'),
                  subtitle: appProvider.translate('เครื่องเสีย / เงินไม่เข้า', 'Broken machine / payment'),
                  onTap: () => Navigator.push(context, smoothRoute(const ReportIssueScreen())),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------
  // เลือกหอพัก
  // ---------------------------------------------------------------
  Widget _buildDormListHeader(AppProvider appProvider) {
    return _buildSectionTitle(
      appProvider.translate('เลือกหอพัก', 'Choose a dormitory'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_currentPosition == null)
            const Padding(
              padding: EdgeInsets.only(right: 4),
              child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.5)),
            ),
          TextButton(
            onPressed: () => Navigator.push(context, smoothRoute(AllDormitoriesScreen(currentPosition: _currentPosition))),
            style: TextButton.styleFrom(
              foregroundColor: AppConstants.primaryTextOf(context),
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              textStyle: const TextStyle(fontFamily: AppConstants.fontFamily, fontSize: 15, fontWeight: FontWeight.w600),
            ),
            child: Text(appProvider.translate('ดูทั้งหมด', 'See all')),
          ),
        ],
      ),
    );
  }

  Widget _buildDormList(AppProvider appProvider) {
    return StreamBuilder<QuerySnapshot>(
      key: ValueKey(_retry),
      stream: FirebaseFirestore.instance.collection(AppConstants.colDormitory).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return SliverToBoxAdapter(
            child: StateView.error(
              title: appProvider.translate('โหลดข้อมูลหอพักไม่สำเร็จ', 'Could not load dormitories'),
              retryLabel: appProvider.translate('ลองใหม่', 'Retry'),
              onRetry: () => setState(() => _retry++),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SliverSkeletonList(item: DormRowSkeleton(), count: 4);
        }
        var dorms = snapshot.data?.docs.toList() ?? [];
        if (dorms.isEmpty) {
          return SliverToBoxAdapter(
            child: StateView(
              icon: Icons.domain_disabled_rounded,
              title: appProvider.translate('ยังไม่มีหอพักในระบบ', 'No dormitories yet'),
            ),
          );
        }
        if (_currentPosition != null) {
          double distOf(QueryDocumentSnapshot d) {
            final loc = DormLocation.fromDoc(d.data() as Map<String, dynamic>);
            return Geolocator.distanceBetween(_currentPosition!.latitude, _currentPosition!.longitude, loc.lat, loc.lng);
          }

          dorms.sort((a, b) => distOf(a).compareTo(distOf(b)));
        }
        return StreamBuilder<Set<String>>(
          stream: _saved,
          builder: (context, sSnap) {
            final saved = sSnap.data ?? const <String>{};
            return StreamBuilder<Map<String, List<Map<String, dynamic>>>>(
              stream: _washersByDorm,
              builder: (context, wSnap) {
                final byDorm = wSnap.data;
                final now = DateTime.now();
                return SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final doc = dorms[index];
                        final dormData = doc.data() as Map<String, dynamic>;
                        final dormName = (dormData['Dormitory_name'] as String?) ?? appProvider.translate('ไม่ระบุ', 'Unknown');
                        final dormAddress = (dormData['Dormitory_address'] as String?) ?? appProvider.translate('ไม่มีข้อมูลที่อยู่', 'No address info');
                        final imageUrl = (dormData['Dormitory_image_url'] as String?) ?? '';
                        final dormLoc = DormLocation.fromDoc(dormData);
                        final lat = dormLoc.lat;
                        final lng = dormLoc.lng;
                        String distanceText = '';
                        if (_currentPosition != null && lat != 0 && lng != 0) {
                          final dist = Geolocator.distanceBetween(_currentPosition!.latitude, _currentPosition!.longitude, lat, lng) * 1.3;
                          distanceText = appProvider.translate('${(dist / 1000).toStringAsFixed(1)} กม.', '${(dist / 1000).toStringAsFixed(1)} km');
                        }
                        final avail = byDorm == null ? null : DormAvailability.compute(byDorm[doc.id] ?? const [], now);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _DormRow(
                            dormId: doc.id,
                            name: dormName,
                            address: dormAddress,
                            imageUrl: imageUrl,
                            distanceText: distanceText,
                            saved: saved.contains(doc.id),
                            avail: avail,
                            t: appProvider,
                            onTap: () => Navigator.push(
                              context,
                              smoothRoute(DormitoryDetailScreen(
                                dormName: dormName,
                                dormId: doc.id,
                                lat: lat,
                                lng: lng,
                                imageUrl: imageUrl,
                                distanceText: distanceText.isEmpty ? null : distanceText,
                              )),
                            ),
                          ),
                        ).animate().fadeIn(duration: 400.ms, delay: (300 + (index.clamp(0, 8) * 60)).ms).slideY(begin: 0.1, end: 0, curve: Curves.easeOutCubic);
                      },
                      childCount: dorms.length,
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

}

/// การ์ดปุ่มในกริด 2×2 (มุม 22)
class _ShortcutTile extends StatelessWidget {
  final Widget art;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlight;
  final Widget? badge;
  const _ShortcutTile({required this.art, required this.title, required this.subtitle, required this.onTap, this.highlight = false, this.badge});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final fg = highlight ? AppColors.onHighlight : tk.ink;
    final sub = highlight ? AppColors.onHighlight : tk.text2;
    return Semantics(
      button: true,
      label: '$title · $subtitle',
      child: PressableScale(
        pressedScale: 0.97,
        child: Material(
          color: highlight ? AppColors.highlight : tk.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: highlight ? BorderSide.none : BorderSide(color: tk.divider),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ExcludeSemantics(
              child: SizedBox(
                height: 108,
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Padding(padding: const EdgeInsets.only(top: 4), child: art),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: fg)),
                              Text(subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: sub, fontFeatures: AppText.tabular)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (badge != null) Positioned(right: 12, top: 12, child: badge!),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// การ์ด "คิวของฉัน" — จำนวนคิว + เปลี่ยนเป็นสี highlight เมื่อถึงคิว
class _MyQueueShortcut extends StatefulWidget {
  final String uid;
  final AppProvider t;
  const _MyQueueShortcut({required this.uid, required this.t});

  @override
  State<_MyQueueShortcut> createState() => _MyQueueShortcutState();
}

class _MyQueueShortcutState extends State<_MyQueueShortcut> {
  StreamSubscription<List<MyQueueRef>>? _refSub;
  final Map<String, StreamSubscription> _subs = {};
  final Map<String, Map<String, dynamic>?> _queue = {};
  List<MyQueueRef> _refs = const [];
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    if (widget.uid.isEmpty) return;
    _refSub = DormBookingService.watchMyQueues(widget.uid).listen((refs) {
      final ids = refs.map((r) => r.washerId).toSet();
      for (final id in _subs.keys.where((k) => !ids.contains(k)).toList()) {
        _subs.remove(id)?.cancel();
        _queue.remove(id);
      }
      for (final id in ids) {
        if (_subs.containsKey(id)) continue;
        _subs[id] = FirebaseFirestore.instance
            .collection(AppConstants.colWasher)
            .doc(id)
            .collection(AppConstants.colQueue)
            .doc(widget.uid)
            .snapshots()
            .listen((d) {
          if (mounted) setState(() => _queue[id] = d.data());
        });
      }
      if (mounted) setState(() => _refs = refs);
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _activeExpiry() != null) setState(() {});
    });
  }

  /// เวลาหมดสิทธิ์ของคิวที่ "ถึงคิวแล้ว" ที่ใกล้ที่สุด
  DateTime? _activeExpiry() {
    DateTime? best;
    var anyActive = false;
    for (final q in _queue.values) {
      if (q == null) continue;
      if (AppConstants.queueStatusOf(q['Queue_status']) != AppConstants.queueActive) continue;
      anyActive = true;
      final exp = (q['Queue_expires_at'] as Timestamp?)?.toDate();
      if (exp != null && (best == null || exp.isBefore(best))) best = exp;
    }
    return anyActive ? (best ?? DateTime.now()) : null;
  }

  @override
  void dispose() {
    _refSub?.cancel();
    for (final s in _subs.values) {
      s.cancel();
    }
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final tk = context.sak;
    final count = _queue.values.where((q) => q != null).length;
    final expiry = _activeExpiry();
    final String subtitle;
    if (expiry != null) {
      final left = expiry.difference(DateTime.now());
      subtitle = left.inSeconds > 0
          ? t.translate('ถึงคิวแล้ว · เหลือ ${formatMmss(left.inSeconds)}', "It's your turn · ${formatMmss(left.inSeconds)} left")
          : t.translate('ถึงคิวแล้ว!', "It's your turn!");
    } else if (count > 0) {
      subtitle = t.translate('รออยู่ $count คิว', '$count waiting');
    } else {
      subtitle = t.translate('ยังไม่มีคิว', 'No queue yet');
    }
    return _ShortcutTile(
      art: SakArt.ticket(size: 40, number: count > 0 ? '$count' : null),
      title: t.translate('คิวของฉัน', 'My queue'),
      subtitle: subtitle,
      highlight: expiry != null,
      badge: count > 0 && _refs.isNotEmpty
          ? Container(
              constraints: const BoxConstraints(minWidth: 22),
              height: 22,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: tk.isDark && expiry == null ? tk.primaryFill : AppColors.ink, borderRadius: BorderRadius.circular(AppRadius.chip)),
              child: Text('$count', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
            )
          : null,
      onTap: () => Navigator.push(context, smoothRoute(const MyQueuesScreen())),
    );
  }
}

/// การ์ดหอในหน้าแรก: รูป 76 + ชื่อ (+ ดาว) + ที่อยู่ + ระยะทาง + ป้ายว่าง
class _DormRow extends StatelessWidget {
  final String dormId;
  final String name;
  final String address;
  final String imageUrl;
  final String distanceText;
  final bool saved;
  final DormAvailability? avail;
  final AppProvider t;
  final VoidCallback onTap;
  const _DormRow({
    required this.dormId,
    required this.name,
    required this.address,
    required this.imageUrl,
    required this.distanceText,
    required this.saved,
    required this.avail,
    required this.t,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final a = avail;
    Widget? pill;
    if (a != null && a.total > 0) {
      final free = a.free > 0;
      pill = Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: free ? (tk.isDark ? tk.tone(StatusTone.free).background : AppColors.successSoft) : (tk.isDark ? tk.tone(StatusTone.maint).background : AppColors.neutralSoft),
          borderRadius: BorderRadius.circular(AppRadius.chip),
        ),
        child: Text(
          free
              ? t.translate('ว่าง ${a.free}/${a.total}', '${a.free}/${a.total} free')
              : (a.allClosed ? t.translate('ปิด 0/${a.total}', 'Closed 0/${a.total}') : t.translate('เต็ม 0/${a.total}', 'Full 0/${a.total}')),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: free ? (tk.isDark ? tk.tone(StatusTone.free).foreground : AppColors.success) : tk.text2,
            fontFeatures: AppText.tabular,
          ),
        ),
      );
    }
    return PressableScale(
      pressedScale: 0.98,
      child: Material(
        color: tk.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: tk.divider)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Hero(
                  tag: 'dorm_image_$dormId',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      width: 76,
                      height: 76,
                      color: tk.soft,
                      alignment: Alignment.center,
                      child: imageUrl.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: imageUrl,
                              width: 76,
                              height: 76,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => SakArt.building(size: 44),
                            )
                          : SakArt.building(size: 44),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(name,
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: tk.ink)),
                          ),
                          if (saved) ...[const SizedBox(width: 6), SakArt.star(size: 18, semanticLabel: t.translate('บันทึกไว้', 'Saved'))],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(address, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: tk.text2, fontSize: 13)),
                      if (distanceText.isNotEmpty || pill != null) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (distanceText.isNotEmpty) ...[
                              Text(distanceText, style: TextStyle(color: tk.primaryText, fontSize: 13, fontWeight: FontWeight.w700)),
                              const SizedBox(width: 8),
                            ],
                            if (pill != null) pill,
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 20, color: tk.text3),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
