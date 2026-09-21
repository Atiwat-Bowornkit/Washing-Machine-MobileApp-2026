import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'wash_screen.dart';
import 'queue_screen.dart';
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
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppConstants.errorColor.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppConstants.errorColor.withOpacity(0.3), width: 1.5),
                    ),
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.report_problem_rounded, color: Colors.white, size: 20),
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
          padding: const EdgeInsets.all(20),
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

                return Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Theme.of(context).brightness == Brightness.dark ? Colors.black45 : Colors.black.withOpacity(0.03),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      )
                    ],
                    border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.05)),
                  ),
                  child: InkWell(
                    onTap: () {
                      if (isMaintenance) {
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
                        _showJoinQueueSheet(
                          context,
                          appProvider,
                          washerId: washers[index].id,
                          name: name,
                          location: location,
                          price: price,
                          finishTime: finishTime,
                        );
                        return;
                      }

                      _navigateToWash(context, washers[index].id, name, location, price, status, finishTime);
                    },
                    borderRadius: BorderRadius.circular(24),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: statusColor.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Icon(statusIcon, color: statusColor, size: 28),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, letterSpacing: -0.5),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Container(
                                          width: 8, height: 8,
                                          decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          isMaintenance
                                            ? appProvider.translate('ปิดปรับปรุง', 'Maintenance')
                                            : (isOffline
                                              ? appProvider.translate('ขาดการเชื่อมต่อ', 'Offline')
                                              : (isBusy 
                                                ? appProvider.translate('กำลังทำงาน', 'In Use') 
                                                : appProvider.translate('พร้อมใช้งาน • ฿$price', 'Ready • ฿$price'))),
                                          style: TextStyle(color: statusColor, fontWeight: FontWeight.w600, fontSize: 13),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (isBusy && !isOffline && !isMaintenance && finishTime != null)
                                BusyWasherTimer(
                                  finishTime: finishTime, 
                                  appProvider: appProvider,
                                  washerId: washers[index].id,
                                  washerName: name,
                                  userId: data['Current_User_ID'],
                                )
                              else
                                Icon(Icons.chevron_right_rounded, color: Theme.of(context).iconTheme.color?.withOpacity(0.3)),
                            ],
                          ),
                          if (isBusy && !isOffline && !isMaintenance && finishTime != null) ...[
                            const SizedBox(height: 16),
                            BusyWasherProgress(finishTime: finishTime, totalMinutes: durationMinutes),
                          ],
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(Icons.location_on_outlined, color: Theme.of(context).hintColor, size: 14),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  '$location • $maxLoad kg',
                                  style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
              childCount: washers.length,
            ),
          ),
        );
      },
    );
  }

  void _showJoinQueueSheet(
    BuildContext context,
    AppProvider appProvider, {
    required String washerId,
    required String name,
    required String location,
    required int price,
    required Timestamp? finishTime,
  }) {
    // ตำแหน่งคิว/จำนวนคิว/ผ้าตกค้างยังเป็น mock ผูกกับตัวเครื่อง (deterministic) รอต่อ Firestore QUEUE จริง
    final int queueTotal = (washerId.hashCode.abs() % 3) + 2;
    final int myPosition = queueTotal;
    final bool clothesDetected = washerId.hashCode.abs() % 2 == 0;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 28),
          decoration: BoxDecoration(
            color: Theme.of(sheetContext).cardColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: AppConstants.warningColor.withOpacity(0.1), borderRadius: BorderRadius.circular(16)),
                    child: const Icon(Icons.local_laundry_service_rounded, color: AppConstants.warningColor, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, letterSpacing: -0.5)),
                        Text(
                          appProvider.translate('เครื่องนี้กำลังถูกใช้งานโดยผู้ใช้อื่น', 'Currently in use by another user'),
                          style: TextStyle(fontSize: 12.5, color: Theme.of(sheetContext).hintColor),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(sheetContext).brightness == Brightness.dark ? Colors.white10 : Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(appProvider.translate('มีคิวรออยู่', 'People waiting'), style: TextStyle(color: Theme.of(sheetContext).hintColor, fontSize: 14)),
                        Text(appProvider.translate('$queueTotal คิว', '$queueTotal in queue'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      ],
                    ),
                    const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1, thickness: 0.5)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(appProvider.translate('ลำดับคิวของคุณ', 'Your position'), style: TextStyle(color: Theme.of(sheetContext).hintColor, fontSize: 14)),
                        Text(appProvider.translate('คิวที่ $myPosition', '#$myPosition'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppConstants.primaryColor)),
                      ],
                    ),
                    if (clothesDetected) ...[
                      const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1, thickness: 0.5)),
                      Row(
                        children: [
                          const Icon(Icons.warning_rounded, color: AppConstants.warningColor, size: 16),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              appProvider.translate('อาจมีผ้าตกค้างในเครื่องหลังซักเสร็จ', 'Clothes may be left in the machine after this cycle'),
                              style: const TextStyle(color: AppConstants.warningColor, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      child: Text(appProvider.translate('ปิด', 'Close'), style: TextStyle(color: Theme.of(sheetContext).hintColor, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppConstants.primaryColor,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        elevation: 0,
                      ),
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => QueueScreen(
                              washerId: washerId,
                              dormitoryId: widget.dormId,
                              washerName: name,
                              location: location,
                              price: price,
                              currentFinishTime: finishTime,
                              queuePosition: myPosition,
                              queueTotal: queueTotal,
                              clothesDetected: clothesDetected,
                            ),
                          ),
                        );
                      },
                      child: Text(appProvider.translate('จองคิว', 'Join Queue'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _navigateToWash(BuildContext context, String id, String name, String loc, int price, String status, dynamic finishTime) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => WashScreen(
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: Colors.orange.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
      child: Text(_timeLeft, style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold, fontSize: 13)),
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
      borderRadius: BorderRadius.circular(8),
      child: LinearProgressIndicator(
        value: _progress,
        minHeight: 8,
        backgroundColor: const Color(0xFF00EAFF).withOpacity(0.05),
        valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF00EAFF)),
      ),
    );
  }
}
