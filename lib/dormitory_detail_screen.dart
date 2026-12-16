import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'animations.dart';
import 'wash_screen.dart';
import 'queue_screen.dart';
import 'report_issue_screen.dart';
import 'constants.dart';
import 'usage_limit.dart';
import 'dorm_booking_ui.dart';
import 'ui_kit.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'dorm_status.dart';
import 'hero_kit.dart';
import 'sak_art.dart';

class DormitoryDetailScreen extends StatefulWidget {
  final String dormName;
  final String dormId;
  final double lat;
  final double lng;
  final String imageUrl;

  /// ระยะทางที่คำนวณแล้วจากหน้าก่อน เช่น "2.2 กม." (ไม่บังคับ)
  final String? distanceText;

  const DormitoryDetailScreen({
    super.key,
    required this.dormName,
    required this.dormId,
    required this.lat,
    required this.lng,
    this.imageUrl = '',
    this.distanceText,
  });

  @override
  State<DormitoryDetailScreen> createState() => _DormitoryDetailScreenState();
}

class _DormitoryDetailScreenState extends State<DormitoryDetailScreen> {
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    // 🚀 ตั้งเวลา Refresh UI ทุก 10 วินาที เพื่อเช็คสถานะ Offline แบบ Real-time
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  late final Stream<QuerySnapshot> _washerStream = FirebaseFirestore.instance
      .collection(AppConstants.colWasher)
      .where('Dormitory_ID', isEqualTo: widget.dormId)
      .snapshots();
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _dormStream =
      FirebaseFirestore.instance.collection(AppConstants.colDormitory).doc(widget.dormId).snapshots();
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  late final Stream<Set<String>> _savedStream = _uid == null ? Stream.value(const <String>{}) : SavedDormsService.watch(_uid);
  int _retry = 0;

  static const double _headerHeight = 270;
  static const double _overlap = 52;

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final tk = context.sak;

    return Scaffold(
      backgroundColor: tk.background,
      body: StreamBuilder<QuerySnapshot>(
        key: ValueKey(_retry),
        stream: _washerStream,
        builder: (context, snapshot) {
          final washers = snapshot.data?.docs ?? const <QueryDocumentSnapshot>[];
          final loading = snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData;
          Widget? overlapChild;
          if (loading) {
            overlapChild = const WasherTileSkeleton();
          } else if (!snapshot.hasError && washers.isNotEmpty) {
            overlapChild = DormBookingCard(dormId: widget.dormId, dormName: widget.dormName, washers: washers).animate().fadeIn(duration: 400.ms);
          }
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _buildHeader(context, appProvider, overlapChild)),
              ..._buildWasherSlivers(appProvider, snapshot, washers),
            ],
          );
        },
      ),
    );
  }

  /// หัวรูปหอ ~270 มุมล่าง 32 + การ์ดจองคิวทับขอบ 52 (mockup 11)
  Widget _buildHeader(BuildContext context, AppProvider appProvider, Widget? overlapChild) {
    final top = MediaQuery.paddingOf(context).top;
    final h = _headerHeight + top;
    final header = ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      child: SizedBox(
        height: h,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Hero(
              tag: 'dorm_image_${widget.dormId}',
              child: widget.imageUrl.isNotEmpty
                  ? CachedNetworkImage(imageUrl: widget.imageUrl, fit: BoxFit.cover)
                  : Container(color: AppConstants.primaryOf(context)),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.35),
                    Colors.transparent,
                    AppColors.ink.withValues(alpha: 0.88),
                  ],
                  stops: const [0, 0.35, 1],
                ),
              ),
            ),
            // ปุ่มแก้ว 44: ย้อนกลับ / ดาวบันทึก / แจ้งปัญหาหอพัก
            Positioned(
              top: top + 16,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  _GlassButton(
                    icon: Icons.chevron_left_rounded,
                    iconSize: 26,
                    tooltip: appProvider.translate('ย้อนกลับ', 'Back'),
                    onTap: () => Navigator.pop(context),
                  ),
                  const Spacer(),
                  StreamBuilder<Set<String>>(
                    stream: _savedStream,
                    builder: (context, snap) {
                      final saved = snap.data?.contains(widget.dormId) ?? false;
                      final uid = _uid;
                      return _GlassButton(
                        icon: saved ? Icons.star_rounded : Icons.star_border_rounded,
                        iconColor: saved ? AppColors.warm : Colors.white,
                        tooltip: saved
                            ? appProvider.translate('เลิกบันทึกหอพัก', 'Unsave dormitory')
                            : appProvider.translate('บันทึกหอพัก', 'Save dormitory'),
                        onTap: uid == null
                            ? null
                            : () {
                                HapticFeedback.selectionClick();
                                SavedDormsService.toggle(uid, widget.dormId, save: !saved).catchError((Object e) {
                                  debugPrint('save dorm: $e');
                                });
                              },
                      );
                    },
                  ),
                  const SizedBox(width: 10),
                  _GlassButton(
                    icon: Icons.error_outline_rounded,
                    tooltip: appProvider.translate('แจ้งปัญหาหอพัก', 'Report a dormitory issue'),
                    onTap: () => _reportDorm(context),
                  ),
                ],
              ),
            ),
            // ชื่อหอ + ที่อยู่ · ระยะทาง
            Positioned(
              left: 20,
              right: 20,
              bottom: (overlapChild == null ? 0 : _overlap) + 18,
              child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: _dormStream,
                builder: (context, snap) {
                  final address = (snap.data?.data()?['Dormitory_address'] as String?) ?? '';
                  final sub = [if (address.isNotEmpty) address, if (widget.distanceText != null) widget.distanceText!].join(' · ');
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.dormName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700)),
                      if (sub.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.place_outlined, size: 16, color: AppColors.onPrimaryMuted),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(sub,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: AppColors.onPrimaryMuted, fontSize: 13, fontWeight: FontWeight.w500)),
                            ),
                          ],
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: overlapChild == null
          ? header
          : Stack(
              children: [
                header,
                Padding(padding: EdgeInsets.fromLTRB(20, h - _overlap, 20, 0), child: overlapChild),
              ],
            ),
    );
  }

  Future<void> _reportDorm(BuildContext context) async {
    final appProvider = Provider.of<AppProvider>(context, listen: false);
    final washerCheck = await FirebaseFirestore.instance
        .collection(AppConstants.colWasher)
        .where('Dormitory_ID', isEqualTo: widget.dormId)
        .limit(1)
        .get();

    if (washerCheck.docs.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(appProvider.translate('ไม่มีเครื่องซักผ้าในหอพักนี้', 'No washing machines in this dormitory')),
            backgroundColor: AppConstants.warningColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
      return;
    }

    if (context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ReportIssueScreen(
            washerId: 'DORMITORY',
            washerName: appProvider.translate('แจ้งปัญหาหอพัก / ทั่วไป', 'General / Dormitory Issue'),
            dormitoryId: widget.dormId,
          ),
        ),
      );
    }
  }

  List<Widget> _buildWasherSlivers(AppProvider appProvider, AsyncSnapshot<QuerySnapshot> snapshot, List<QueryDocumentSnapshot> washers) {
    final tk = context.sak;
    if (snapshot.hasError) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: StateView.error(
            title: appProvider.translate('โหลดรายการเครื่องไม่สำเร็จ', 'Could not load machines'),
            message: appProvider.translate('ตรวจสอบอินเทอร์เน็ตแล้วลองใหม่อีกครั้ง', 'Check your connection and try again'),
            retryLabel: appProvider.translate('ลองใหม่', 'Retry'),
            onRetry: () => setState(() => _retry++),
          ),
        ),
      ];
    }
    if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
      return const [
        SliverSkeletonList(item: WasherTileSkeleton(), count: 3, padding: EdgeInsets.fromLTRB(20, 20, 20, 32)),
      ];
    }
    if (washers.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: StateView(
            icon: Icons.local_laundry_service_outlined,
            title: appProvider.translate('ยังไม่มีเครื่องซักผ้าในหอพักนี้', 'No washing machines yet'),
            message: appProvider.translate('เครื่องซักผ้าของหอนี้จะแสดงที่นี่เมื่อเปิดให้บริการ', 'Machines will appear here once available'),
          ),
        ),
      ];
    }

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  appProvider.translate('เครื่องซักผ้า · ${washers.length} เครื่อง', 'Washers · ${washers.length}'),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.ink),
                ),
              ),
              Text(appProvider.translate('อัปเดตอัตโนมัติ', 'Live updates'), style: TextStyle(fontSize: 12, color: tk.text2)),
            ],
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) => _buildWasherCard(appProvider, washers[index], index),
            childCount: washers.length,
          ),
        ),
      ),
    ];
  }

  Widget _buildWasherCard(AppProvider appProvider, QueryDocumentSnapshot doc, int index) {
    final tk = context.sak;
    var data = doc.data() as Map<String, dynamic>;
    String name = data['Washer_name'] ?? 'Machine';
    int status = AppConstants.washerStatusOf(data['Washer_status']);
    int price = int.tryParse(data['Washer_price']?.toString() ?? '40') ?? 40;
    String location = data['Washer_location'] ?? widget.dormName;
    String washerTypeId = (data['Washer_Type_ID'] as String?) ?? '';

    bool isBusy = status == AppConstants.washerBusy;
    bool isMaintenance = status == AppConstants.washerMaintenance;
    bool isExplicitOffline = status == AppConstants.washerOffline;
    Timestamp? finishTime = data['Washer_finish_time'];
    Timestamp? lastSeen = data['Washer_last_seen'];

    // 🚀 OFFLINE DETECTION: คำนวณอัตโนมัติจากเวลาที่เห็นล่าสุด
    bool isCalculatedOffline = false;
    if (lastSeen != null) {
      final difference = DateTime.now().difference(lastSeen.toDate());
      if (difference.inMinutes >= AppConstants.offlineThresholdMinutes) {
        isCalculatedOffline = true;
      }
    }
    bool isOffline = isExplicitOffline || isCalculatedOffline;

    // 🚀 LOCAL OVERRIDE (Timer Done)
    if (isBusy && !isOffline && !isMaintenance && finishTime != null) {
      if (DateTime.now().isAfter(finishTime.toDate())) {
        isBusy = false;
        status = AppConstants.washerReady;
      }
    }

    final int durationSeconds = AppConstants.washDurationSeconds(data['Washer_duration']);
    final int durationMinutes = (durationSeconds / 60).ceil();
    final int queueCount = (data['Queue_count'] as num?)?.toInt() ?? 0;
    final bool clothesDetected = data['Clothes_detected'] == true;

    final freeColor = tk.isDark ? tk.tone(StatusTone.free).foreground : AppColors.success;
    final warnColor = tk.isDark ? tk.tone(StatusTone.warn).foreground : AppColors.onHighlight;
    Color statusColor = freeColor;
    String statusLabel = isMaintenance
        ? appProvider.translate('ปิดปรับปรุง', 'Maintenance')
        : (isOffline
            ? appProvider.translate('ขาดการเชื่อมต่อ', 'Offline')
            : (isBusy ? appProvider.translate('กำลังทำงาน', 'In use') : appProvider.translate('พร้อมใช้งาน', 'Ready')));
    if (isMaintenance || isOffline) {
      statusColor = tk.text2;
    } else if (isBusy) {
      statusColor = tk.primaryText;
    }
    // 👕 เครื่องว่าง/ซักเสร็จแล้ว แต่ยังมีผ้าอยู่ในเครื่อง
    if (!isMaintenance && !isOffline && !isBusy && clothesDetected) {
      statusLabel += appProvider.translate(' · มีผ้าอยู่ในเครื่อง', ' · Laundry inside');
      statusColor = warnColor;
    }
    // ☕ ใช้งานต่อเนื่องครบกำหนด → เครื่องพัก (lib/usage_limit.dart)
    final DateTime? restUntil = (!isMaintenance && !isOffline && !isBusy) ? UsageLimit.restingUntil(data, DateTime.now()) : null;
    if (restUntil != null) {
      final at = DateFormat('HH:mm').format(restUntil);
      statusLabel = appProvider.translate('พักเครื่อง · ถึง $at น.', 'Resting · until $at');
      statusColor = warnColor;
    }
    final isUnavailable = isMaintenance || isOffline;
    final showTimer = isBusy && !isOffline && !isMaintenance && finishTime != null;

    void onTap() {
      if (isMaintenance) {
        HapticFeedback.mediumImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(appProvider.translate('เครื่องนี้กำลังปิดปรับปรุง', 'This machine is under maintenance')),
            backgroundColor: AppConstants.errorColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          ),
        );
        return;
      }
      if (isOffline) {
        HapticFeedback.mediumImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(appProvider.translate('เครื่องนี้ขาดการเชื่อมต่อ (Offline)', 'This machine is offline')),
            backgroundColor: AppConstants.offlineColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          ),
        );
        return;
      }
      final currentUid = FirebaseAuth.instance.currentUser?.uid;
      final washerUserId = data['Current_User_ID'];
      // เครื่องถูกใช้งานโดยคนอื่น หรือมีคิวรออยู่ → ไปหน้าคิว (ดูคิว / จองคิว / เริ่มซักเมื่อถึงคิว)
      if ((isBusy && washerUserId != currentUid) || (!isBusy && queueCount > 0) || restUntil != null) {
        HapticFeedback.selectionClick();
        _openQueue(context, doc.id, name, location, price, durationMinutes);
        return;
      }
      HapticFeedback.selectionClick();
      _navigateToWash(context, doc.id, name, location, price, status, finishTime);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        margin: EdgeInsets.zero,
        radius: 20,
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Opacity(
          opacity: isUnavailable ? 0.6 : 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SakArt.washer(size: 36, water: showTimer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: tk.ink)),
                        const SizedBox(height: 2),
                        FutureBuilder<DocumentSnapshot?>(
                          future: washerTypeId.isNotEmpty
                              ? FirebaseFirestore.instance.collection(AppConstants.colWasherType).doc(washerTypeId).get()
                              : Future<DocumentSnapshot?>.value(null),
                          builder: (context, typeSnap) {
                            String maxLoad = '10';
                            if (typeSnap.hasData && typeSnap.data?.exists == true) {
                              maxLoad = ((typeSnap.data!.data() as Map<String, dynamic>)['Capacity_kg'])?.toString() ?? '10';
                            }
                            return Row(
                              children: [
                                Container(width: 6, height: 6, decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle)),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text.rich(
                                    TextSpan(children: [
                                      TextSpan(text: statusLabel, style: TextStyle(color: statusColor, fontWeight: FontWeight.w600)),
                                      TextSpan(text: ' · $location · $maxLoad kg', style: TextStyle(color: tk.text2)),
                                    ]),
                                    style: const TextStyle(fontSize: 12.5),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (showTimer)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        BusyWasherTimer(
                          finishTime: finishTime,
                          appProvider: appProvider,
                          washerId: doc.id,
                          washerName: name,
                          userId: data['Current_User_ID'],
                        ),
                        Text(appProvider.translate('เหลือ', 'left'), style: TextStyle(fontSize: 12, color: tk.text2)),
                      ],
                    )
                  else if (!isUnavailable && !isBusy)
                    Text('฿$price',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: tk.ink, fontFeatures: AppText.tabular)),
                ],
              ),
              if (showTimer) ...[
                const SizedBox(height: 12),
                BusyWasherProgress(finishTime: finishTime, totalSeconds: durationSeconds),
              ],
              // จำนวนคิวของเครื่องนี้ (จองได้ที่การ์ดจองคิวด้านบน)
              if (!isUnavailable) ...[
                const SizedBox(height: 10),
                Text(
                  queueCount > 0
                      ? appProvider.translate('คิว $queueCount/${AppConstants.maxQueuePerWasher}', 'Queue $queueCount/${AppConstants.maxQueuePerWasher}')
                      : appProvider.translate('ยังไม่มีคิว', 'No queue'),
                  style: TextStyle(color: tk.text2, fontSize: 12.5),
                ),
              ],
            ],
          ),
        ),
      ),
    ).animate().fadeIn(duration: 400.ms, delay: (index.clamp(0, 8) * 60).ms).slideY(begin: 0.1, end: 0, curve: Curves.easeOutCubic);
  }

  void _openQueue(BuildContext context, String id, String name, String loc, int price, int durationMinutes) {
    Navigator.push(
      context,
      smoothRoute(QueueScreen(
        washerId: id,
        washerName: name,
        dormitoryId: widget.dormId,
        location: loc,
        price: price,
        durationMinutes: durationMinutes,
      )),
    );
  }

  void _navigateToWash(BuildContext context, String id, String name, String loc, int price, int status, dynamic finishTime) {
    Navigator.push(
      context,
      smoothRoute(
        WashScreen(
          washerId: id,
          dormitoryId: widget.dormId,
          washerName: name,
          location: loc,
          price: price,
          initialStatus: status,
          initialFinishTime: finishTime,
        ),
      ),
    );
  }
}

// Support Classes
class BusyWasherTimer extends StatefulWidget {
  final Timestamp finishTime;
  final AppProvider appProvider;
  final String washerId;
  final String washerName;
  final String? userId;

  const BusyWasherTimer({
    super.key, 
    required this.finishTime, 
    required this.appProvider,
    required this.washerId,
    required this.washerName,
    this.userId,
  });

  @override
  State<BusyWasherTimer> createState() => _BusyWasherTimerState();
}

class _BusyWasherTimerState extends State<BusyWasherTimer> {
  Timer? _timer;
  String _timeLeft = "00:00";

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      final remaining = widget.finishTime.toDate().difference(DateTime.now());
      if (remaining.isNegative) {
        setState(() => _timeLeft = widget.appProvider.translate("เสร็จสิ้น", "Done"));
        timer.cancel();
        // ไม่ต้องสั่งลบใน Database เพราะ Backend จัดการแล้ว
      } else {
        setState(() {
          _timeLeft = "${remaining.inMinutes.toString().padLeft(2, '0')}:${(remaining.inSeconds % 60).toString().padLeft(2, '0')}";
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _timeLeft,
      style: TextStyle(
        color: context.sak.primaryText,
        fontWeight: FontWeight.w700,
        fontSize: 17,
        fontFeatures: AppText.tabular,
      ),
    );
  }
}

class BusyWasherProgress extends StatefulWidget {
  final Timestamp finishTime;
  final int totalSeconds;
  const BusyWasherProgress({super.key, required this.finishTime, required this.totalSeconds});

  @override
  State<BusyWasherProgress> createState() => _BusyWasherProgressState();
}

class _BusyWasherProgressState extends State<BusyWasherProgress> {
  Timer? _timer;
  double _progress = 0.0;

  @override
  void initState() {
    super.initState();
    _updateProgress();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (timer) {
      if (mounted) _updateProgress();
    });
  }

  void _updateProgress() {
    final now = DateTime.now();
    final finish = widget.finishTime.toDate();
    final totalSeconds = widget.totalSeconds;
    if (totalSeconds <= 0) {
      if (mounted) setState(() => _progress = 1.0);
      return;
    }
    final remainingSeconds = finish.difference(now).inSeconds;
    double p = (totalSeconds - remainingSeconds) / totalSeconds;
    p = p.clamp(0.0, 1.0);
    if (mounted) setState(() => _progress = p);
    if (p >= 1.0) _timer?.cancel();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.chip),
      child: LinearProgressIndicator(
        value: _progress,
        minHeight: 6,
        backgroundColor: context.sak.soft,
        valueColor: AlwaysStoppedAnimation<Color>(context.sak.primaryText),
      ),
    );
  }
}


/// ปุ่มกลมแก้ว 44 บนรูปหอ
class _GlassButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String tooltip;
  final Color iconColor;
  final double iconSize;
  const _GlassButton({required this.icon, required this.onTap, required this.tooltip, this.iconColor = Colors.white, this.iconSize = 22});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tooltip,
        child: Tooltip(
          message: tooltip,
          child: Material(
            color: Colors.black.withValues(alpha: 0.32),
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(width: 44, height: 44, child: Icon(icon, size: iconSize, color: iconColor)),
            ),
          ),
        ),
      );
}
