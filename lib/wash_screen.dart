import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'home_screens.dart';
import 'report_issue_screen.dart';
import 'topup_screen.dart';
import 'app_provider.dart';
import 'notification_service.dart';
import 'constants.dart';
import 'clothes_inside_banner.dart';
import 'animations.dart';
import 'queue_service.dart';
import 'queue_screen.dart';
import 'washer_service.dart';
import 'usage_limit.dart';
import 'ui_tokens.dart';

class WashScreen extends StatefulWidget {
  final String washerId;
  final String dormitoryId;
  final String washerName;
  final String location;
  final int price;
  final int initialStatus; // AppConstants.washerReady / washerBusy ...
  final Timestamp? initialFinishTime;
  // มาจากหน้าคิว → แสดงขั้นที่ผ่านแล้ว (จองคิว / รอคิว) ในสำรับขั้นที่ 4 · null = เปิดจาก QR/รหัสเครื่อง
  final DateTime? bookedAt;
  final DateTime? turnAt;

  const WashScreen({
    super.key, 
    required this.washerId, 
    required this.dormitoryId,
    required this.washerName, 
    required this.location, 
    required this.price,
    required this.initialStatus,
    this.initialFinishTime,
    this.bookedAt,
    this.turnAt,
  });

  @override
  State<WashScreen> createState() => _WashScreenState();
}

class _WashScreenState extends State<WashScreen> {
  bool _isWashing = false;
  bool _isStarting = false;
  int _startCountdown = 5;
  Timer? _timer;
  Timer? _startTimer;
  
  int _totalSeconds = 1800; // Default 30 minutes
  int _remainingSeconds = 1800; 
  String _brand = '-';
  String _maxLoad = '-';
  String _dormName = '';
  DateTime? _finishAt; // เวลาซักเสร็จของรอบที่กำลังซัก

  final User? currentUser = FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _dormName = widget.location; // Fallback
    _fetchWasherData();
    _fetchDormitoryName();
    if (widget.initialStatus == AppConstants.washerBusy && widget.initialFinishTime != null) {
      _startTicking(widget.initialFinishTime!.toDate());
    }
  }

  Future<void> _fetchDormitoryName() async {
    try {
      DocumentSnapshot dormDoc = await FirebaseFirestore.instance
          .collection(AppConstants.colDormitory)
          .doc(widget.dormitoryId)
          .get();
      if (dormDoc.exists && mounted) {
        setState(() {
          _dormName = (dormDoc.data() as Map<String, dynamic>)['Dormitory_name'] ?? widget.location;
        });
      }
    } catch (e) {
      debugPrint('Error fetching dorm name: $e');
    }
  }

  Future<void> _fetchWasherData() async {
    try {
      DocumentSnapshot doc = await FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .doc(widget.washerId)
          .get();
      
      if (doc.exists && mounted) {
        var data = doc.data() as Map<String, dynamic>;
        final int durationSeconds = AppConstants.washDurationSeconds(data['Washer_duration']);
        
        // Fetch WASHER_BRAND using Washer_Brand_ID
        String brandName = 'Unknown Brand';
        final brandId = data['Washer_Brand_ID'] as String?;
        if (brandId != null && brandId.isNotEmpty) {
          try {
            final brandDoc = await FirebaseFirestore.instance
                .collection(AppConstants.colWasherBrand)
                .doc(brandId)
                .get();
            if (brandDoc.exists) {
              brandName = (brandDoc.data() as Map<String, dynamic>)['Brand_name']?.toString() ?? brandName;
            }
          } catch (_) {}
        }

        // Fetch WASHER_TYPE using Washer_Type_ID
        String maxLoad = '10.5';
        final typeId = data['Washer_Type_ID'] as String?;
        if (typeId != null && typeId.isNotEmpty) {
          try {
            final typeDoc = await FirebaseFirestore.instance
                .collection(AppConstants.colWasherType)
                .doc(typeId)
                .get();
            if (typeDoc.exists) {
              maxLoad = (typeDoc.data() as Map<String, dynamic>)['Capacity_kg']?.toString() ?? maxLoad;
            }
          } catch (_) {}
        }

        setState(() {
          _totalSeconds = durationSeconds;
          _brand = brandName;
          _maxLoad = maxLoad;
          
          if (!_isWashing) {
            _remainingSeconds = _totalSeconds;
          }
        });
      }
    } catch (e) {
      debugPrint('Error fetching washer data: $e');
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _startTimer?.cancel();
    super.dispose();
  }

  /// "30 นาที" หรือ "10 วินาที" (กรณีตั้งเวลาสั้นไว้ทดสอบ)
  String _durationLabel(AppProvider appProvider) {
    if (_totalSeconds < 60) return '$_totalSeconds ${appProvider.translate('วินาที', 'sec')}';
    final m = _totalSeconds ~/ 60, s = _totalSeconds % 60;
    return s == 0
        ? '$m ${appProvider.translate('นาที', 'min')}'
        : '$m ${appProvider.translate('นาที', 'min')} $s ${appProvider.translate('วินาที', 'sec')}';
  }

  String _formatTime(int seconds) {
    if (seconds <= 0) return "00:00";
    int minutes = seconds ~/ 60; 
    int secs = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  Future<void> _processPaymentAndStart() async {
    if (currentUser == null) return;
    final appProvider = Provider.of<AppProvider>(context, listen: false);
    try {
      DocumentSnapshot washerDoc = await FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .doc(widget.washerId)
          .get();
      
      if (washerDoc.exists) {
        var data = washerDoc.data() as Map<String, dynamic>;
        
        // 🚀 MAINTENANCE CHECK
        if (AppConstants.washerStatusOf(data['Washer_status']) == AppConstants.washerMaintenance) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(appProvider.translate('เครื่องนี้กำลังปิดปรับปรุง ไม่สามารถเริ่มทำงานได้', 'Machine is under maintenance, cannot start')),
                backgroundColor: AppConstants.errorColor,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              )
            );
          }
          return;
        }

        // 🚀 OFFLINE DETECTION
        Timestamp? lastSeen = data['Washer_last_seen'];
        if (lastSeen != null) {
          final diff = DateTime.now().difference(lastSeen.toDate());
          if (diff.inMinutes >= AppConstants.offlineThresholdMinutes) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(appProvider.translate('เครื่องนี้ขาดการเชื่อมต่อ ไม่สามารถเริ่มทำงานได้', 'Machine is offline, cannot start')),
                  backgroundColor: AppConstants.offlineColor,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                )
              );
            }
            return;
          }
        }
      }

      // 🚦 QUEUE CHECK: ถ้ามีคิวรออยู่ เฉพาะคิวแรกเท่านั้นที่เริ่มซักได้
      // (ผ้าค้างในเครื่องไม่ล็อคการใช้งาน — แค่แจ้งเตือน)
      final queueDocs = await QueueService.fetchQueue(widget.washerId);
      DocumentReference? myQueueRef;
      if (queueDocs.isNotEmpty) {
        if (queueDocs.first.data()['Queue_User_ID'] != currentUser!.uid) {
          if (mounted) _showQueueRequired(appProvider, queueDocs.length);
          return;
        }
        myQueueRef = queueDocs.first.reference;
      }

      // Washer_duration เป็นนาที (ทศนิยมได้ เช่น 0.17 ≈ 10 วินาที สำหรับทดสอบ)
      final int durationSeconds = AppConstants.washDurationSeconds(
          washerDoc.exists ? (washerDoc.data() as Map<String, dynamic>)['Washer_duration'] : null);

      // Add a 5-second starting delay so the countdown begins after the machine actually starts
      DateTime finishTime = DateTime.now().add(Duration(seconds: durationSeconds)).add(const Duration(seconds: 5)); 
      Timestamp finishTimestamp = Timestamp.fromDate(finishTime);

      DocumentReference userRef = FirebaseFirestore.instance.collection(AppConstants.colUser).doc(currentUser!.uid);
      DocumentReference washerRef = FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(widget.washerId);

      await FirebaseFirestore.instance.runTransaction((transaction) async {
        DocumentSnapshot userSnap = await transaction.get(userRef);
        var balanceData = (userSnap.data() as Map<String, dynamic>)['User_balance'] ?? 0;
        int currentBalance = (balanceData is num) ? balanceData.toInt() : (int.tryParse(balanceData.toString()) ?? 0);

        DocumentSnapshot washerSnap = await transaction.get(washerRef);
        final washerData = (washerSnap.data() as Map<String, dynamic>?) ?? {};
        // กันสองคนกดเริ่มพร้อมกัน (ถ้าเลยเวลาซักเสร็จแล้วแต่สถานะยังค้าง busy ให้เริ่มได้)
        final Timestamp? runningUntil = washerData['Washer_finish_time'] as Timestamp?;
        if (AppConstants.washerStatusOf(washerData['Washer_status']) == AppConstants.washerBusy &&
            runningUntil != null &&
            runningUntil.toDate().isAfter(DateTime.now())) {
          throw Exception('เครื่องนี้กำลังถูกใช้งานอยู่');
        }

        DocumentSnapshot? myQueueSnap;
        if (myQueueRef != null) myQueueSnap = await transaction.get(myQueueRef);

        // ⏳ จำกัดใช้งานต่อเนื่อง 5 ชม.: ถ้ารอบนี้จะเกิน → ต้องพักเครื่อง 30 นาทีก่อน
        final txNow = DateTime.now();
        final restUntil = UsageLimit.blockedUntil(washerData, txNow);
        if (restUntil != null) throw _MachineRestingException(restUntil);

        if (currentBalance < widget.price) throw Exception('เงินในวอลเล็ตไม่เพียงพอ');
        
        transaction.update(userRef, {'User_balance': currentBalance - widget.price});

        DocumentReference historyRef = FirebaseFirestore.instance.collection(AppConstants.colUsageHistory).doc();

        final Map<String, dynamic> washerUpdate = {
          'Washer_status': AppConstants.washerBusy,               
          'Washer_command': 1,                   
          'Washer_finish_time': finishTimestamp, 
          'Current_User_ID': currentUser!.uid, 
          'Current_Usage_ID': historyRef.id, // ESP32 ใช้เขียนสรุปเซนเซอร์ของรอบนี้
          // ตัวนับใช้งานต่อเนื่อง (ดู usage_limit.dart)
          'Run_streak_seconds': UsageLimit.streakAfterStart(washerData, txNow, durationSeconds),
          'Last_cycle_end_at': finishTimestamp,
        };
        // ใช้สิทธิ์คิวแล้ว → ลบคิวของตัวเองออก
        if (myQueueSnap != null && myQueueSnap.exists) {
          final queueCount = (washerData['Queue_count'] as num?)?.toInt() ?? 1;
          transaction.delete(myQueueSnap.reference);
          washerUpdate['Queue_count'] = queueCount > 0 ? queueCount - 1 : 0;
        }
        // ใช้คิวแล้ว (หรือซักโดยไม่ได้จอง) → ลบเครื่องนี้ออกจาก "คิวของฉัน"
        transaction.update(userRef, {'Active_queues.${widget.washerId}': FieldValue.delete()});
        transaction.update(washerRef, washerUpdate);

        transaction.set(historyRef, {
          'User_ID': currentUser!.uid,
          'Washer_ID': widget.washerId,
          'UsageHistory_price': widget.price,
          'created_at': Timestamp.now(),
          'UsageHistory_duration': double.parse((durationSeconds / 60).toStringAsFixed(2)),
        });

        DocumentReference notifyRef = FirebaseFirestore.instance
            .collection(AppConstants.colUser)
            .doc(currentUser!.uid)
            .collection(AppConstants.colNotification)
            .doc();
        transaction.set(notifyRef, {
          'title': 'เริ่มการซักผ้า',
          'subtitle': 'เครื่องซักผ้า ${widget.washerName} เริ่มทำงานแล้ว ระบบได้หักเงินจากวอลเล็ตของท่านจำนวน ฿${widget.price}',
          'created_at': Timestamp.now(),
          'type': 'wash',
          'is_unread': true,
        });
      });

      if (myQueueRef != null) QueueService.renumber(widget.washerId);

      setState(() {
        _isStarting = true;
        _startCountdown = 5;
      });

      _startTimer?.cancel();
      _startTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() {
          _startCountdown--;
          if (_startCountdown <= 0) {
            timer.cancel();
            _isStarting = false;
            
            _totalSeconds = durationSeconds;
            _startTicking(finishTime);
          }
        });
      });

      if (!mounted) return;
      if (appProvider.notificationsEnabled) {
        await NotificationService().scheduleNotification(
          888, 
          appProvider.translate('การซักผ้าเสร็จสิ้น', 'Wash Complete'),
          appProvider.translate(
            'เครื่องซักผ้า ${widget.washerName} ทำงานเสร็จสิ้นแล้ว กรุณานำผ้าออกภายใน ${AppConstants.durationLabel(AppConstants.clothesRemoveGrace)}',
            'Washing machine ${widget.washerName} has finished. Please remove your laundry within ${AppConstants.durationLabel(AppConstants.clothesRemoveGrace, thai: false)}.'
          ), 
          finishTime,               
        );
      }

    } on _MachineRestingException catch (e) {
      if (mounted) {
        final until = DateFormat('HH:mm').format(e.until);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(appProvider.translate(
            'เครื่องใช้งานต่อเนื่องครบ ${AppConstants.durationLabel(AppConstants.maxContinuous)} ต้องพักเครื่องถึง $until น.',
            'Machine reached its ${AppConstants.durationLabel(AppConstants.maxContinuous, thai: false)} limit. Resting until $until',
          )),
          backgroundColor: AppConstants.warningColor,
        ));
      }
    } catch (e) {
      if (e.toString().contains('เงินในวอลเล็ตไม่เพียงพอ')) {
        if (mounted) {
          _showInsufficientBalanceDialog(appProvider);
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('ข้อผิดพลาด: $e'), 
              backgroundColor: AppConstants.errorColor,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            )
          );
        }
      }
    }
  }

  void _showQueueRequired(AppProvider appProvider, int queueLength) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(appProvider.translate(
          'เครื่องนี้มีคิวรออยู่ $queueLength คิว กรุณาจองคิวก่อนใช้งาน',
          'This machine has $queueLength in queue. Please join the queue first.',
        )),
        backgroundColor: AppConstants.warningColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
    );
    Navigator.pushReplacement(
      context,
      smoothRoute(QueueScreen(
        washerId: widget.washerId,
        washerName: widget.washerName,
        dormitoryId: widget.dormitoryId,
        location: widget.location,
        price: widget.price,
        durationMinutes: (_totalSeconds / 60).ceil(),
      )),
    );
  }

  void _showInsufficientBalanceDialog(AppProvider appProvider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppConstants.cardRadius)),
        contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 8),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: AppConstants.warningColor.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: const Icon(Icons.account_balance_wallet_outlined, color: AppConstants.warningColor, size: 28),
            ).animate().scale(begin: const Offset(0.6, 0.6), duration: 400.ms, curve: Curves.easeOutBack),
            const SizedBox(height: 16),
            Text(
              appProvider.translate('ยอดเงินไม่เพียงพอ', 'Insufficient Balance'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              appProvider.translate(
                'เงินในวอลเล็ตไม่พอสำหรับการซักครั้งนี้ (฿${widget.price}) กรุณาเติมเงินก่อน',
                'Your balance isn\'t enough for this wash (฿${widget.price}). Please top up first.'
              ),
              style: TextStyle(color: Theme.of(context).hintColor, fontSize: 14, height: 1.4),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(appProvider.translate('ไว้ทีหลัง', 'Later')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.push(context, smoothRoute(const TopupScreen()));
                  },
                  child: Text(appProvider.translate('เติมเงิน', 'Top up')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// หมดเวลาซัก → ปิดรอบ (ถ้าเครื่องอื่นปิดให้ไปแล้วจะไม่ทำซ้ำ ป้องกันส่งคำสั่งหยุดซ้ำ)
  Future<void> _stopWashing() async {
    // รอให้เลยช่วงเผื่อเวลาเล็กน้อย ให้ตรงกับเงื่อนไขใน WasherService
    await Future.delayed(WasherService.grace + const Duration(milliseconds: 500));
    final userId = await WasherService.finishIfExpired(widget.washerId);
    if (userId != null) await WasherService.notifyWashDone(userId, widget.washerName);
  }

  void _startTicking(DateTime finishAt) {
    _timer?.cancel();
    _finishAt = finishAt;

    setState(() {
      _isWashing = true;
      _remainingSeconds = finishAt.difference(DateTime.now()).inSeconds;
      if (_remainingSeconds < 0) _remainingSeconds = 0;
    });
    
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          _remainingSeconds--; 
          if (_remainingSeconds <= 0) {
            _isWashing = false;
            _finishAt = null;
            timer.cancel();
            _stopWashing(); 
          }
        });
      }
    });
  }


  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final t = appProvider;

    return Scaffold(
      backgroundColor: UiTokens.backgroundOf(context),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildTopBar(t),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                child: _isStarting
                    ? _buildStartingOverlay(t)
                    : ListView(
                        key: ValueKey('content-$_isWashing'),
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                        children: [
                          _buildHeroCard(t).animate().fadeIn(duration: 400.ms).slideY(begin: 0.05, end: 0, curve: Curves.easeOutCubic),
                          // 👕 เครื่องว่าง/ซักเสร็จแล้ว แต่ยังมีผ้าอยู่
                          if (!_isWashing) ClothesInsideBanner(washerId: widget.washerId),
                          const SizedBox(height: 16),
                          _buildTimeline(t).animate().fadeIn(duration: 300.ms, delay: 100.ms),
                          if (!_isWashing) ...[
                            const SizedBox(height: 16),
                            _buildMachineInfo(t).animate().fadeIn(duration: 300.ms, delay: 160.ms),
                          ],
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _isStarting ? null : _buildActionBar(t),
    );
  }

  // ---------- แถบบน: ย้อนกลับ · ชื่อเครื่อง · แจ้งปัญหา ----------
  Widget _buildTopBar(AppProvider t) {
    final dormName = _dormName.isNotEmpty ? _dormName : widget.location;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Row(
        children: [
          _isStarting
              ? const SizedBox(width: 44, height: 44)
              : RoundIconButton(
                  icon: Icons.chevron_left_rounded,
                  tooltip: t.translate('ย้อนกลับ', 'Back'),
                  onPressed: () => Navigator.pop(context),
                ),
          Expanded(
            child: Column(
              children: [
                Text(
                  widget.washerName,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (dormName.isNotEmpty)
                  Text(dormName, style: TextStyle(fontSize: 12.5, color: UiTokens.mutedOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          _isStarting
              ? const SizedBox(width: 44, height: 44)
              : RoundIconButton(
                  icon: Icons.error_outline_rounded,
                  tooltip: t.translate('แจ้งปัญหา', 'Report'),
                  onPressed: _openReport,
                ),
        ],
      ),
    );
  }

  /// เวลาเริ่ม/เสร็จของรอบนี้ (ถ้ายังไม่ซัก = ถ้าเริ่มตอนนี้)
  DateTime get _finish => _finishAt ?? DateTime.now().add(Duration(seconds: _totalSeconds));
  DateTime get _start => _finish.subtract(Duration(seconds: _totalSeconds));

  String _capacityLabel() => _maxLoad == '-' ? '' : '${_maxLoad.replaceAll(RegExp(r'\.0$'), '')} กก.';

  // ---------- การ์ดกรมท่า: เหลือเวลา / ใช้เวลาซัก ----------
  Widget _buildHeroCard(AppProvider t) {
    final hm = DateFormat('HH:mm');
    double progress = _isWashing && _totalSeconds > 0 ? (1 - (_remainingSeconds / _totalSeconds)) : 0.0;
    progress = progress.clamp(0.0, 1.0);
    final dormName = _dormName.isNotEmpty ? _dormName : widget.location;
    final meta = [
      '฿${widget.price}',
      if (_capacityLabel().isNotEmpty) _capacityLabel(),
      if (dormName.isNotEmpty) dormName,
    ].join(' · ');
    const muted = TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: UiTokens.onNavyMuted);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: UiTokens.navy, borderRadius: BorderRadius.circular(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isWashing ? t.translate('เหลือเวลา', 'Remaining') : t.translate('ใช้เวลาซัก', 'Wash time'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: UiTokens.onNavyMuted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _isWashing ? _formatTime(_remainingSeconds) : _formatTime(_totalSeconds),
                      style: const TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.w700,
                        height: 1.05,
                        color: Colors.white,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              _HeroChip(
                label: _isWashing ? t.translate('กำลังซัก', 'Washing') : t.translate('พร้อมใช้งาน', 'Ready'),
                dotColor: _isWashing ? const Color(0xFF7DD3FC) : const Color(0xFF86EFAC),
                pulse: _isWashing,
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_isWashing) ...[
            SoftProgressBar(value: progress),
            const SizedBox(height: 14),
            Row(
              children: [
                Text('${t.translate('เริ่ม', 'Start')} ${hm.format(_start)}', style: muted),
                const SizedBox(width: 8),
                Expanded(child: Text(meta, style: muted, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 8),
                Text(hm.format(_finish), style: muted),
              ],
            ),
          ] else
            Row(
              children: [
                Expanded(child: Text(meta, style: muted, maxLines: 1, overflow: TextOverflow.ellipsis)),
                Ticker(
                  builder: (_, now) => Text(
                    t.translate('ถ้าเริ่มตอนนี้ เสร็จ ${hm.format(now.add(Duration(seconds: _totalSeconds)))}',
                        'Start now, done ${hm.format(now.add(Duration(seconds: _totalSeconds)))}'),
                    style: muted,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  void _openReport() {
    Navigator.push(
      context,
      smoothRoute(
        ReportIssueScreen(
          washerId: widget.washerId,
          washerName: widget.washerName,
          dormitoryId: widget.dormitoryId,
        ),
      ),
    );
  }

  Widget _buildStartingOverlay(AppProvider appProvider) {
    return Padding(
      key: const ValueKey('starting'),
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            transitionBuilder: (child, animation) => ScaleTransition(
              scale: Tween(begin: 0.7, end: 1.0).animate(animation),
              child: FadeTransition(opacity: animation, child: child),
            ),
            child: Text(
              '$_startCountdown',
              key: ValueKey(_startCountdown),
              style: TextStyle(
                fontSize: 64,
                fontWeight: FontWeight.w600,
                color: AppConstants.primaryTextOf(context),
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _buildProgressBar((5 - _startCountdown) / 5, AppConstants.primaryTextOf(context)),
          const SizedBox(height: 28),
          Text(
            appProvider.translate('กำลังเริ่มเครื่อง', 'Starting the machine'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            appProvider.translate(
              'กำลังส่งคำสั่งไปยังเครื่องซักผ้า กรุณารอสักครู่',
              'Sending the start command to the machine. Please wait.'
            ),
            style: TextStyle(fontSize: 14, color: Theme.of(context).hintColor, height: 1.5),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 60),
        ],
      ),
    );
  }

  Widget _buildProgressBar(double value, Color color) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => LinearProgressIndicator(
          value: v,
          minHeight: 10,
          backgroundColor: AppConstants.borderOf(context),
          valueColor: AlwaysStoppedAnimation<Color>(color),
        ),
      ),
    );
  }

  // ---------- ลำดับเหตุการณ์ ----------
  Widget _buildTimeline(AppProvider t) {
    Widget card(DateTime now) {
      final hm = DateFormat('HH:mm');
      final finish = _isWashing ? _finish : now.add(Duration(seconds: _totalSeconds));
      final start = finish.subtract(Duration(seconds: _totalSeconds));
      final notifyAt = finish.subtract(AppConstants.notifyAhead);
      final pickupBy = finish.add(AppConstants.clothesRemoveGrace);
      final notified = _isWashing && !now.isBefore(notifyAt);
      final aheadLabel = AppConstants.durationLabel(AppConstants.notifyAhead, thai: t.language == 'th');

      final rows = <_TimelineRow>[
        _isWashing
            ? _TimelineRow(state: _StepState.done, label: t.translate('เริ่มซัก', 'Started'), time: hm.format(start))
            : _TimelineRow(
                state: _StepState.current,
                label: t.translate('ชำระเงินและเริ่มซัก', 'Pay & start'),
                time: t.translate('ตอนนี้', 'Now'),
                sub: t.translate('หักเงิน ฿${widget.price} จากวอลเล็ต', '฿${widget.price} from your wallet'),
              ),
        _TimelineRow(
          state: !_isWashing ? _StepState.pending : (notified ? _StepState.done : _StepState.current),
          label: t.translate('กำลังซัก', 'Washing'),
          time: _isWashing && !notified ? t.translate('ตอนนี้', 'Now') : _durationLabel(t),
          sub: _isWashing && !notified
              ? t.translate('ไปทำอย่างอื่นได้เลย ไม่ต้องรอหน้าเครื่อง', 'Feel free to leave, no need to wait here')
              : null,
        ),
        _TimelineRow(
          state: notified ? _StepState.current : _StepState.pending,
          icon: Icons.notifications_none_rounded,
          label: t.translate('แจ้งเตือนล่วงหน้า', 'Heads-up'),
          time: hm.format(notifyAt),
          sub: t.translate('อีก $aheadLabel จะซักเสร็จ', '$aheadLabel before done'),
        ),
        _TimelineRow(state: _StepState.pending, label: t.translate('ซักเสร็จ', 'Done'), time: hm.format(finish)),
        _TimelineRow(
          state: _StepState.pending,
          label: t.translate('เอาผ้าออกภายใน', 'Take laundry out by'),
          time: hm.format(pickupBy),
          sub: t.translate('หลังจากนั้นคิวถัดไปจะเริ่มนับเวลา', "After that the next person's turn starts"),
          last: true,
        ),
      ];

      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: UiTokens.surfaceOf(context),
          borderRadius: BorderRadius.circular(24),
          boxShadow: UiTokens.shadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isWashing ? t.translate('ลำดับเหตุการณ์', 'Timeline') : t.translate('ลำดับเหตุการณ์ (ถ้าเริ่มตอนนี้)', 'Timeline (if you start now)'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            ...rows,
          ],
        ),
      );
    }

    // ซักอยู่: อัปเดตเมื่อถึงเวลาแจ้งเตือน · ยังไม่ซัก: เวลาเลื่อนตามนาฬิกา
    return Ticker(builder: (_, now) => card(now));
  }

  // ---------- ข้อมูลเครื่อง (ก่อนเริ่มซัก) ----------
  Widget _buildMachineInfo(AppProvider t) {
    Widget row(IconData icon, String label, String value) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            Icon(icon, size: 18, color: UiTokens.mutedOf(context)),
            const SizedBox(width: 10),
            Text(label, style: TextStyle(fontSize: 14, color: UiTokens.mutedOf(context))),
            const SizedBox(width: 12),
            Expanded(
              child: Text(value,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: UiTokens.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: UiTokens.shadow,
      ),
      child: Column(
        children: [
          row(Icons.sell_outlined, t.translate('ยี่ห้อ', 'Brand'), _brand),
          row(Icons.scale_outlined, t.translate('ความจุ', 'Capacity'), _maxLoad == '-' ? '-' : '$_maxLoad kg'),
          row(Icons.location_on_outlined, t.translate('ตำแหน่ง', 'Location'), widget.location),
        ],
      ),
    );
  }

  // ---------- ปุ่มล่าง + ลิงก์แจ้งปัญหา ----------
  Widget _buildActionBar(AppProvider t) {
    final dark = UiTokens.isDark(context);
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    const textStyle = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);

    final button = _isWashing
        ? ElevatedButton(
            style: ElevatedButton.styleFrom(
              elevation: 0,
              backgroundColor: dark ? Colors.white10 : UiTokens.soft,
              foregroundColor: dark ? Colors.white : UiTokens.navy,
              shape: shape,
              textStyle: textStyle,
            ),
            onPressed: () => Navigator.pushAndRemoveUntil(context, fadeRoute(const HomeScreen()), (route) => false),
            child: Text(t.translate('กลับหน้าแรก', 'Back to Home')),
          )
        : ElevatedButton(
            style: ElevatedButton.styleFrom(
              elevation: 0,
              backgroundColor: UiTokens.navy,
              foregroundColor: Colors.white,
              shape: shape,
              textStyle: textStyle,
            ),
            onPressed: () => _onStartPressed(t),
            child: Text(t.translate('เริ่มซักผ้า · ฿${widget.price}', 'Start washing · ฿${widget.price}')),
          );

    return Container(
      color: UiTokens.backgroundOf(context),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.of(context).padding.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PressableScale(pressedScale: 0.97, child: SizedBox(width: double.infinity, height: 52, child: button)),
          const SizedBox(height: 6),
          TextButton(
            onPressed: _openReport,
            style: TextButton.styleFrom(minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 8)),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(
                  text: t.translate('พบปัญหากับเครื่องนี้? ', 'Problem with this machine? '),
                  style: TextStyle(color: dark ? const Color(0xFFCBD5E1) : UiTokens.text2, fontWeight: FontWeight.w400),
                ),
                TextSpan(
                  text: t.translate('แจ้งปัญหา', 'Report it'),
                  style: TextStyle(color: dark ? const Color(0xFF9DB7E0) : UiTokens.accent, fontWeight: FontWeight.w600),
                ),
              ]),
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _onStartPressed(AppProvider appProvider) async {
    HapticFeedback.lightImpact();
    // 🚀 Fetch fresh status before showing dialog
    try {
      DocumentSnapshot doc = await FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .doc(widget.washerId)
          .get();
      if (doc.exists) {
        var data = doc.data() as Map<String, dynamic>;

        // 🚀 Check maintenance
        if (AppConstants.washerStatusOf(data['Washer_status']) == AppConstants.washerMaintenance) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(appProvider.translate('เครื่องนี้กำลังปิดปรับปรุง', 'This machine is under maintenance')),
                backgroundColor: AppConstants.errorColor,
              )
            );
          }
          return;
        }

        // 🚀 Check offline
        Timestamp? lastSeen = data['Washer_last_seen'];
        if (lastSeen != null) {
          final diff = DateTime.now().difference(lastSeen.toDate());
          if (diff.inMinutes >= AppConstants.offlineThresholdMinutes) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(appProvider.translate('เครื่องนี้ขาดการเชื่อมต่อ (Offline)', 'This machine is offline')),
                  backgroundColor: AppConstants.offlineColor,
                )
              );
            }
            return;
          }
        }
      }
    } catch (e) {
      debugPrint('Error checking machine status: $e');
    }
    if (mounted) {
      _showPaymentSheet(appProvider);
    }
  }

  void _showPaymentSheet(AppProvider appProvider) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      // ให้ sheet สูงตามเนื้อหา (ค่าเริ่มต้นจำกัด ~56% ของจอ ทำให้ปุ่มล้น)
      isScrollControlled: true,
      builder: (sheetContext) {
        Widget row(String label, String value, {bool emphasize = false, Color? color}) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Text(label, style: TextStyle(fontSize: 14, color: Theme.of(sheetContext).hintColor)),
                const Spacer(),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: emphasize ? 18 : 14,
                    fontWeight: emphasize ? FontWeight.w600 : FontWeight.w500,
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          );
        }

        return Container(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + MediaQuery.of(sheetContext).padding.bottom),
          decoration: BoxDecoration(
            color: Theme.of(sheetContext).scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: AppConstants.borderOf(sheetContext), borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(height: 20),
              Text(
                appProvider.translate('ยืนยันการซักผ้า', 'Confirm Washing'),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: Theme.of(sheetContext).cardColor,
                  borderRadius: BorderRadius.circular(AppConstants.cardRadius),
                  border: Border.all(color: AppConstants.borderOf(sheetContext)),
                ),
                child: StreamBuilder<DocumentSnapshot>(
                  stream: FirebaseFirestore.instance.collection(AppConstants.colUser).doc(currentUser?.uid).snapshots(),
                  builder: (context, snapshot) {
                    int? balance;
                    if (snapshot.hasData && snapshot.data!.exists) {
                      final raw = (snapshot.data!.data() as Map<String, dynamic>)['User_balance'] ?? 0;
                      balance = raw is num ? raw.toInt() : int.tryParse(raw.toString());
                    }
                    final after = balance != null ? balance - widget.price : null;

                    return Column(
                      children: [
                        row(appProvider.translate('เครื่อง', 'Machine'), widget.washerName),
                        row(appProvider.translate('ตำแหน่ง', 'Location'), widget.location),
                        row(appProvider.translate('เวลาซัก', 'Duration'), _durationLabel(appProvider)),
                        const Divider(height: 20),
                        row(appProvider.translate('ยอดเงินในวอลเล็ต', 'Wallet balance'), balance != null ? '฿$balance' : '-'),
                        row(
                          appProvider.translate('คงเหลือหลังชำระ', 'Balance after'),
                          after != null ? '฿$after' : '-',
                          color: after != null && after < 0 ? AppConstants.errorColor : null,
                        ),
                        const Divider(height: 20),
                        row(appProvider.translate('ยอดชำระ', 'Total'), '฿${widget.price}', emphasize: true, color: AppConstants.primaryTextOf(context)),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      child: Text(appProvider.translate('ยกเลิก', 'Cancel')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: () {
                        HapticFeedback.mediumImpact();
                        Navigator.pop(sheetContext);
                        _processPaymentAndStart();
                      },
                      child: Text(appProvider.translate('ชำระและเริ่มซัก', 'Pay & Start')),
                    ),
                  ),
                ],
              ),
            ],
          ),
          ),
        );
      },
    );
  }
}

// ============================================================
// ชิปสถานะบนการ์ดกรมท่า
// ============================================================
class _HeroChip extends StatelessWidget {
  final String label;
  final Color dotColor;
  final bool pulse;
  const _HeroChip({required this.label, required this.dotColor, this.pulse = false});

  @override
  Widget build(BuildContext context) {
    Widget dot = Container(width: 8, height: 8, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle));
    if (pulse) {
      dot = dot.animate(onPlay: (c) => c.repeat(reverse: true)).fade(begin: 1, end: 0.35, duration: 800.ms);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          dot,
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// ============================================================
// แถวในไทม์ไลน์ (จุด + เส้นเชื่อม + ข้อความ)
// ============================================================
enum _StepState { done, current, pending }

class _TimelineRow extends StatelessWidget {
  final _StepState state;
  final String label;
  final String? time;
  final String? sub;
  final IconData? icon;
  final bool last;
  const _TimelineRow({required this.state, required this.label, this.time, this.sub, this.icon, this.last = false});

  @override
  Widget build(BuildContext context) {
    final dark = UiTokens.isDark(context);
    final muted = UiTokens.mutedOf(context);
    final accent = dark ? const Color(0xFF9DB7E0) : UiTokens.accent;
    final lineColor = state == _StepState.done ? accent : (dark ? Colors.white12 : UiTokens.divider);

    final Widget marker = switch (state) {
      _StepState.done => Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
          child: Icon(Icons.check_rounded, size: 15, color: dark ? UiTokens.navy : Colors.white),
        ),
      _StepState.current => Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: dark ? Colors.white10 : UiTokens.soft,
            shape: BoxShape.circle,
            border: Border.all(color: accent, width: 2),
          ),
          alignment: Alignment.center,
          child: Container(width: 10, height: 10, decoration: BoxDecoration(color: accent, shape: BoxShape.circle)),
        ),
      _StepState.pending => Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: UiTokens.surfaceOf(context),
            shape: BoxShape.circle,
            border: Border.all(color: dark ? Colors.white24 : UiTokens.ring, width: 2),
          ),
          child: icon != null ? Icon(icon, size: 13, color: muted) : null,
        ),
    };

    final labelStyle = switch (state) {
      _StepState.done => TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: dark ? const Color(0xFFCBD5E1) : UiTokens.text2),
      _StepState.current => TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: accent),
      _StepState.pending => const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    };
    final timeStyle = state == _StepState.current
        ? TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: accent)
        : TextStyle(fontSize: 13, color: muted);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              marker,
              if (!last) Expanded(child: Container(width: 2, constraints: const BoxConstraints(minHeight: 22), color: lineColor)),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 14, top: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(label, style: labelStyle)),
                      if (time != null) Text(time!, style: timeStyle),
                    ],
                  ),
                  if (sub != null) ...[
                    const SizedBox(height: 2),
                    Text(sub!, style: TextStyle(fontSize: 13, color: muted)),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// เครื่องต้องพัก (ใช้งานต่อเนื่องครบ 5 ชม.) — ใช้ภายใน wash_screen
class _MachineRestingException implements Exception {
  final DateTime until;
  _MachineRestingException(this.until);
}
