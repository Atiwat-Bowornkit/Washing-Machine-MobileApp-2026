import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'animations.dart';
import 'wash_screen.dart';
import 'report_issue_screen.dart';
import 'constants.dart';
import 'app_provider.dart';

class DormitoryDetailScreen extends StatefulWidget {
  final String dormName;
  final String dormId;
  final double lat;
  final double lng;
  final String imageUrl;

  const DormitoryDetailScreen({
    super.key,
    required this.dormName,
    required this.dormId,
    required this.lat,
    required this.lng,
    this.imageUrl = '',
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

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: CustomScrollView(
        slivers: [
          _buildAppBar(context),
          _buildWasherList(appProvider),
        ],
      ),
    );
  }

  Widget _buildAppBar(BuildContext context) {
    return SliverAppBar(
      expandedHeight: 240.0,
      pinned: true,
      elevation: 0,
      backgroundColor: AppConstants.primaryColor,
      leading: Padding(
        padding: const EdgeInsets.all(8.0),
        child: CircleAvatar(
          backgroundColor: Colors.black.withOpacity(0.3),
          child: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 18),
            onPressed: () => Navigator.pop(context),
          ),
        ),
      ),
      flexibleSpace: FlexibleSpaceBar(
        title: Text(
          widget.dormName,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 18,
            shadows: [Shadow(color: Colors.black45, blurRadius: 10)],
          ),
        ),
        background: Stack(
          fit: StackFit.expand,
          children: [
            Hero(
              tag: 'dorm_image_${widget.dormId}',
              child: widget.imageUrl.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: widget.imageUrl,
                      fit: BoxFit.cover,
                    )
                  : Container(color: AppConstants.primaryColor),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withOpacity(0.4),
                    Colors.transparent,
                    Colors.black.withOpacity(0.7),
                  ],
                ),
              ),
            ),
            // 🚩 Report Button
            Positioned(
              top: MediaQuery.of(context).padding.top + 10,
              right: 15,
              child: CircleAvatar(
                radius: 20,
                backgroundColor: Colors.black.withOpacity(0.3),
                child: IconButton(
                  tooltip: 'Report',
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.flag_outlined, color: Colors.white, size: 19),
                  onPressed: () async {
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
                            backgroundColor: Colors.orange,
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
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWasherList(AppProvider appProvider) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .where('Dormitory_ID', isEqualTo: widget.dormId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SliverFillRemaining(child: Center(child: CircularProgressIndicator()));
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return SliverFillRemaining(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.local_laundry_service_outlined, size: 64, color: Colors.grey.shade300),
                  const SizedBox(height: 16),
                  Text(
                    appProvider.translate('ไม่มีเครื่องซักผ้าในหอพักนี้', 'No washing machines'),
                    style: const TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                ],
              ),
            ),
          );
        }

        final washers = snapshot.data!.docs;

        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                var data = washers[index].data() as Map<String, dynamic>;
                String name = data['Washer_name'] ?? 'Machine';
                String status = data['Washer_status'] ?? 'ready';
                int price = int.tryParse(data['Washer_price']?.toString() ?? '40') ?? 40;
                String location = data['Washer_location'] ?? widget.dormName;
                String maxLoad = data['Washer_maxload']?.toString() ?? '10';

                bool isBusy = status == 'busy';
                bool isMaintenance = status == 'maintenance';
                bool isExplicitOffline = status == 'offline';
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

                // สรุปว่า Offline หรือไม่ (เป็น Offline ถ้า Database บอกว่าเป็น หรือ เวลาขาดหายนานเกินไป)
                bool isOffline = isExplicitOffline || isCalculatedOffline;

                // 🚀 LOCAL OVERRIDE (Timer Done)
                if (isBusy && !isOffline && !isMaintenance && finishTime != null) {
                  if (DateTime.now().isAfter(finishTime.toDate())) {
                    isBusy = false;
                    status = 'ready';
                    // ไม่ต้องสั่งลบใน Database เพราะ Backend จัดการแล้ว
                  }
                }

                
                dynamic durationData = data['Washer_duration'];
                int durationMinutes = 30;
                if (durationData is num) {
                  durationMinutes = durationData.toInt();
                } else if (durationData is String) {
                  durationMinutes = int.tryParse(durationData) ?? 30;
                }

                Color statusColor = AppConstants.successColor;
                IconData statusIcon = Icons.local_laundry_service_rounded;

                if (isMaintenance) {
                  statusColor = AppConstants.errorColor;
                  statusIcon = Icons.build_circle_rounded;
                } else if (isOffline) {
                  statusColor = AppConstants.offlineColor;
                  statusIcon = Icons.cloud_off_rounded;
                } else if (isBusy) {
                  statusColor = Colors.orange;
                  statusIcon = Icons.local_laundry_service_rounded;
                }

                final statusLabel = isMaintenance
                    ? appProvider.translate('ปิดปรับปรุง', 'Maintenance')
                    : (isOffline
                        ? appProvider.translate('ขาดการเชื่อมต่อ', 'Offline')
                        : (isBusy
                            ? appProvider.translate('กำลังทำงาน', 'In Use')
                            : appProvider.translate('พร้อมใช้งาน', 'Ready')));
                final isUnavailable = isMaintenance || isOffline;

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
                      onTap: () {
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
                      
                        if (isBusy && washerUserId != currentUid) {
                          HapticFeedback.mediumImpact();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(appProvider.translate('เครื่องนี้กำลังถูกใช้งานโดยผู้ใช้อื่น', 'This machine is being used by another user')),
                              backgroundColor: AppConstants.warningColor,
                              behavior: SnackBarBehavior.floating,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                          return;
                        }

                        HapticFeedback.selectionClick();
                        _navigateToWash(context, washers[index].id, name, location, price, status, finishTime);
                      },
                        child: Opacity(
                          opacity: isUnavailable ? 0.6 : 1,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: statusColor.withOpacity(0.1),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(statusIcon, color: statusColor, size: 22),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            name,
                                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 2),
                                          Row(
                                            children: [
                                              Container(
                                                width: 6, height: 6,
                                                decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                                              ),
                                              const SizedBox(width: 6),
                                              Flexible(
                                                child: Text(
                                                  '$statusLabel · $location · $maxLoad kg',
                                                  style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    if (isBusy && !isOffline && !isMaintenance && finishTime != null)
                                      BusyWasherTimer(
                                        finishTime: finishTime,
                                        appProvider: appProvider,
                                        washerId: washers[index].id,
                                        washerName: name,
                                        userId: data['Current_User_ID'],
                                      )
                                    else if (!isUnavailable && !isBusy)
                                      Text(
                                        '฿$price',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 16,
                                          fontFeatures: [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                  ],
                                ),
                                if (isBusy && !isOffline && !isMaintenance && finishTime != null) ...[
                                  const SizedBox(height: 12),
                                  BusyWasherProgress(finishTime: finishTime, totalMinutes: durationMinutes),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ).animate().fadeIn(duration: 400.ms, delay: (index.clamp(0, 8) * 60).ms).slideY(begin: 0.1, end: 0, curve: Curves.easeOutCubic);
              },
              childCount: washers.length,
            ),
          ),
        );
      },
    );
  }

  void _navigateToWash(BuildContext context, String id, String name, String loc, int price, String status, dynamic finishTime) {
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
  bool _hasCleanedUp = false;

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
      style: const TextStyle(
        color: Colors.orange,
        fontWeight: FontWeight.w600,
        fontSize: 16,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    );
  }
}

class BusyWasherProgress extends StatefulWidget {
  final Timestamp finishTime;
  final int totalMinutes;
  const BusyWasherProgress({super.key, required this.finishTime, required this.totalMinutes});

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
    final totalSeconds = widget.totalMinutes * 60;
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
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: _progress,
        minHeight: 4,
        backgroundColor: Colors.orange.withOpacity(0.12),
        valueColor: const AlwaysStoppedAnimation<Color>(Colors.orange),
      ),
    );
  }
}
