import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'wash_screen.dart';
import 'report_issue_screen.dart';
import 'constants.dart';
import 'app_provider.dart';

class DormitoryDetailScreen extends StatelessWidget {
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
          dormName,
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
              tag: 'dorm_image_$dormId',
              child: imageUrl.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: imageUrl,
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
            // 🚩 Report Button (Pro-Max Glassmorphism Style from Secondary)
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
                        
                        // 🔍 Check if this dormitory has any washers
                        final washerCheck = await FirebaseFirestore.instance
                            .collection(AppConstants.colWasher)
                            .where('Dormitory_ID', isEqualTo: dormId)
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
                                dormitoryId: dormId,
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
          .where('Dormitory_ID', isEqualTo: dormId)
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
                String location = data['Washer_location'] ?? dormName;
                String maxLoad = data['Washer_maxload']?.toString() ?? '10';

                bool isBusy = status == 'busy';
                Timestamp? finishTime = data['Washer_finish_time'];

                // 🚀 LOCAL OVERRIDE: ถ้าเห็นว่าเวลาหมดแล้ว ให้เปลี่ยนเป็นว่างทันทีบนหน้าจอ!
                if (isBusy && finishTime != null) {
                  if (DateTime.now().isAfter(finishTime.toDate())) {
                    isBusy = false;
                    status = 'ready';
                    // สั่งเคลียร์ Database แบบเบื้องหลังไปด้วยเลย
                    appProvider.forceCleanupWasher(washers[index].id, name, data['Current_User_ID']);
                  }
                }
                
                // Robust parsing for Washer_duration from Secondary
                dynamic durationData = data['Washer_duration'];
                int durationMinutes = 30;
                if (durationData is num) {
                  durationMinutes = durationData.toInt();
                } else if (durationData is String) {
                  durationMinutes = int.tryParse(durationData) ?? (double.tryParse(durationData)?.toInt() ?? 30);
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
                      final currentUid = FirebaseAuth.instance.currentUser?.uid;
                      final washerUserId = data['Current_User_ID'];
                      
                      // Security Check from Main preserved
                      if (isBusy && washerUserId != currentUid) {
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
                                  color: isBusy ? Colors.orange.withOpacity(0.1) : AppConstants.primaryColor.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Icon(
                                  Icons.local_laundry_service_rounded,
                                  color: isBusy ? Colors.orange : AppConstants.primaryColor,
                                  size: 28,
                                ),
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
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: isBusy ? Colors.orange : AppConstants.successColor,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          isBusy 
                                            ? appProvider.translate('กำลังทำงาน', 'In Use') 
                                            : appProvider.translate('พร้อมใช้งาน • ฿$price', 'Ready • ฿$price'),
                                          style: TextStyle(
                                            color: isBusy ? Colors.orange : AppConstants.successColor, 
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              // Live Timer from Secondary
                              if (isBusy && finishTime != null)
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
                          // Live Progress Bar from Secondary
                          if (isBusy && finishTime != null) ...[
                            const SizedBox(height: 16),
                            BusyWasherProgress(finishTime: finishTime, totalMinutes: durationMinutes),
                          ],
                          const SizedBox(height: 8),
                          // Machine Info Row from Main
                          Row(
                            children: [
                              Icon(Icons.location_on_outlined, color: Theme.of(context).hintColor, size: 14),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  location,
                                  style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Icon(Icons.fitness_center_outlined, color: Theme.of(context).hintColor, size: 14),
                              const SizedBox(width: 4),
                              Text(
                                '$maxLoad kg',
                                style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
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

  void _navigateToWash(BuildContext context, String id, String name, String loc, int price, String status, dynamic finishTime) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => WashScreen(
          washerId: id,
          dormitoryId: dormId,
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

// Support Classes from Secondary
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
        
        // 🚀 สั่งเคลียร์ Database ทันทีที่เวลานับถึง 0
        if (!_hasCleanedUp) {
          _hasCleanedUp = true;
          widget.appProvider.forceCleanupWasher(
            widget.washerId, 
            widget.washerName, 
            widget.userId,
          );
        }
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
      decoration: BoxDecoration(
        color: Colors.orange.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        _timeLeft,
        style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold, fontSize: 13),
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
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        _updateProgress();
      }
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
    
    if (p < 0) p = 0;
    if (p > 1) p = 1;
    
    if (mounted) {
      setState(() => _progress = p);
    }
    
    if (p >= 1.0) {
      _timer?.cancel();
    }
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
