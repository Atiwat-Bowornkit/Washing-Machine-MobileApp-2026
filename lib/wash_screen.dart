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
import 'app_buttons.dart';
import 'app_tokens.dart';
import 'step_stack.dart';
import 'hero_kit.dart';
import 'sak_art.dart';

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
  String _maxLoad = '-';
  String _dormName = '';
  DateTime? _finishAt; // เวลาซักเสร็จของรอบที่กำลังซัก
  DateTime? _doneAt; // ซักเสร็จเมื่อไร (หน้า 16 · นับเวลาเอาผ้าออก)

  late final Stream<DocumentSnapshot> _userStream =
      FirebaseFirestore.instance.collection(AppConstants.colUser).doc(currentUser?.uid).snapshots();
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _washerDocStream =
      FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(widget.washerId).snapshots();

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
        
        // (ยี่ห้อเครื่องไม่แสดงแล้วตั้งแต่ UI รอบ 2 → ไม่ต้องอ่าน WASHER_BRAND)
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
              content: Text('${appProvider.translate('ข้อผิดพลาด', 'Error')}: $e'),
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

  /// 29 · Sheet ยอดเงินไม่พอ
  void _showInsufficientBalanceDialog(AppProvider appProvider) {
    final t = appProvider;
    final exp = _turnExpiry;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final tk = sheetContext.sak;
        return Container(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.paddingOf(sheetContext).bottom),
          decoration: BoxDecoration(color: tk.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
          child: StreamBuilder<DocumentSnapshot>(
            stream: _userStream,
            builder: (context, snap) {
              final raw = (snap.data?.data() as Map<String, dynamic>?)?['User_balance'];
              final balance = raw is num ? raw : (num.tryParse(raw?.toString() ?? '') ?? 0);
              final short = widget.price - balance;
              Widget cell(String label, String value, {Color? color}) => Expanded(
                    child: Column(
                      children: [
                        Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: tk.text2)),
                        const SizedBox(height: 2),
                        Text(value,
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: color ?? tk.ink, fontFeatures: AppText.tabular)),
                      ],
                    ),
                  );
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(width: 40, height: 4, decoration: BoxDecoration(color: tk.ring, borderRadius: BorderRadius.circular(2))),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      SakArt.coin(size: 48),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(t.translate('ยอดเงินไม่เพียงพอ', 'Insufficient balance'),
                                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: tk.ink)),
                            Text(t.translate('เติมเงินก่อน แล้วกลับมาเริ่มซักได้เลย', 'Top up first, then come back to start'),
                                style: TextStyle(fontSize: 13, color: tk.text2)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(color: tk.background, borderRadius: BorderRadius.circular(16)),
                    child: IntrinsicHeight(
                      child: Row(
                        children: [
                          cell(t.translate('ค่าซัก', 'Wash'), '฿${widget.price}'),
                          VerticalDivider(width: 1, color: tk.divider),
                          cell(t.translate('คงเหลือ', 'Balance'), '฿${_money(balance)}'),
                          VerticalDivider(width: 1, color: tk.divider),
                          cell(t.translate('ขาดอีก', 'Short by'), '฿${_money(short < 0 ? 0 : short)}', color: tk.isDark ? tk.tone(StatusTone.offline).foreground : AppColors.danger),
                        ],
                      ),
                    ),
                  ),
                  if (exp != null && exp.isAfter(DateTime.now())) ...[
                    const SizedBox(height: 12),
                    SecondTicker(
                      until: exp,
                      builder: (_, now) => InfoLine(
                        Icons.schedule_rounded,
                        t.translate('คิวยังเป็นของคุณ เหลือเวลาเริ่มซัก ${formatMmss(exp.difference(now).inSeconds)}',
                            'Your spot is held · ${formatMmss(exp.difference(now).inSeconds)} left to start'),
                        iconColor: tk.isDark ? tk.tone(StatusTone.warn).foreground : AppColors.onHighlight,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(child: OutlineCtaButton(label: t.translate('ไว้ทีหลัง', 'Later'), onPressed: () => Navigator.pop(sheetContext))),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: PrimaryButton(
                          label: t.translate('เติมเงิน', 'Top up'),
                          icon: Icons.add_rounded,
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            Navigator.push(context, smoothRoute(const TopupScreen()));
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  static String _money(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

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
    _doneAt = null;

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
            _doneAt = _finishAt ?? DateTime.now();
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
    final t = Provider.of<AppProvider>(context);
    if (_isStarting) return _buildStartingOverlay(t);
    if (_isWashing) return _buildWashing(t);
    if (_doneAt != null) return _buildDone(t);
    return _buildReady(t);
  }

  String get _titleText {
    final dormName = _dormName.isNotEmpty ? _dormName : widget.location;
    return dormName.isEmpty ? widget.washerName : '$dormName · ${widget.washerName}';
  }

  Widget _topBar(AppProvider t) => HeroTopBar(
        leading: HeroIconButton.back(context),
        title: _titleText,
        trailing: HeroIconButton(Icons.error_outline_rounded, tooltip: t.translate('แจ้งปัญหา', 'Report a problem'), onTap: _openReport),
      );

  /// เวลาเริ่ม/เสร็จของรอบนี้ (ถ้ายังไม่ซัก = ถ้าเริ่มตอนนี้)
  DateTime get _finish => _finishAt ?? DateTime.now().add(Duration(seconds: _totalSeconds));

  String _capacityLabel(AppProvider t) =>
      _maxLoad == '-' ? '-' : t.translate('${_maxLoad.replaceAll(RegExp(r'\.0$'), '')} กก.', '${_maxLoad.replaceAll(RegExp(r'\.0$'), '')} kg');

  String _atLabel(AppProvider t, DateTime d) {
    final hm = DateFormat('HH:mm').format(d);
    return t.translate('$hm น.', hm);
  }

  String _minutesLabel(AppProvider t) {
    if (_totalSeconds < 60) return t.translate('$_totalSeconds วิ', '$_totalSeconds s');
    final m = (_totalSeconds / 60).round();
    return t.translate('$m น.', '$m min');
  }

  /// เวลาหมดสิทธิ์ถึงคิว (มาจากหน้าคิว) — null = เปิดจาก QR / ไม่มีคิว
  DateTime? get _turnExpiry => widget.turnAt?.add(AppConstants.queueTurn);

  /// จางเข้า (ไม่เคลื่อนไหวเมื่อเปิด "ลดการเคลื่อนไหว")
  Widget _fadeIn(Widget w, int delayMs) =>
      AppMotion.of(context).reduce ? w : w.animate().fadeIn(duration: 300.ms, delay: delayMs.ms);

  // ---------------------------------------------------------------
  // 14 · ถึงคิว / เริ่มซัก
  // ---------------------------------------------------------------
  /// 14 = มาจากคิว (มี turnAt) · 14b = เริ่มซักทันทีไม่ผ่านคิว (QR / รหัสเครื่อง / แตะเครื่องว่าง) — widget เดียวกัน
  bool get _fromQueue => widget.turnAt != null;

  Widget _buildReady(AppProvider t) {
    final tk = context.sak;
    final exp = _turnExpiry;
    final fromQueue = _fromQueue;
    return HeroPage(
      heroHeight: fromQueue ? 418 : 366,
      overlap: 44,
      hero: Column(
        children: [
          _topBar(t),
          if (fromQueue) ...[
            const SizedBox(height: 14),
            const StepBar4(current: 2),
          ],
          const SizedBox(height: 14),
          HeroChip(
            fromQueue
                ? t.translate('ถึงคิวแล้ว · ${widget.washerName}', "It's your turn · ${widget.washerName}")
                : t.translate('พร้อมใช้งาน · ไม่มีคิว', 'Ready · no queue'),
            dotColor: fromQueue ? AppColors.warm : AppColors.heroDot,
          ),
          const SizedBox(height: 14),
          // ตัวใหญ่ = เวลาที่ใช้ซัก (ไม่มีนับถอยหลัง mm:ss แล้ว) · เวลาเสร็จเลื่อนตามนาฬิกา
          SecondTicker(
            builder: (_, now) => BigDuration(
              seconds: _totalSeconds,
              label: t.translate('ใช้เวลาซัก', 'Wash time'),
              caption: t.translate('ถ้าเริ่มตอนนี้ เสร็จประมาณ ${_atLabel(t, now.add(Duration(seconds: _totalSeconds)))}',
                  'Start now, done ~${_atLabel(t, now.add(Duration(seconds: _totalSeconds)))}'),
            ),
          ),
          const SizedBox(height: 14),
          if (!fromQueue)
            HeroNote(
              icon: Icons.check_rounded,
              tone: HeroNoteTone.glass,
              text: t.translate('ไม่ต้องจองคิว ใส่ผ้า ปิดฝา แล้วกดเริ่มได้เลย', 'No booking needed — load, close the lid and start'),
            )
          else if (exp != null)
            // เส้นตายของคิว (queueTurn) — เลยเวลาแล้วเปลี่ยนข้อความ (การส่งคิวต่อเป็น logic เดิมของ QueueService)
            SecondTicker(
              builder: (_, now) => HeroNote(
                icon: Icons.schedule_rounded,
                text: now.isBefore(exp)
                    ? t.translate('เริ่มก่อน ${_atLabel(t, exp)} ไม่งั้นคิวจะส่งต่อให้คนถัดไป', 'Start before ${_atLabel(t, exp)} or your turn passes on')
                    : t.translate('หมดเวลาเริ่มซักแล้ว คิวอาจส่งต่อให้คนถัดไป', 'Start time is up — your turn may pass on'),
              ),
            ),
        ],
      ),
      bottom: BottomCta(children: [
        StreamBuilder<DocumentSnapshot>(
          stream: _userStream,
          builder: (context, snap) {
            final raw = (snap.data?.data() as Map<String, dynamic>?)?['User_balance'];
            final balance = raw is num ? raw : num.tryParse(raw?.toString() ?? '');
            if (balance == null) return const SizedBox.shrink();
            final after = balance - widget.price;
            return Text.rich(
              TextSpan(children: [
                TextSpan(
                  text: t.translate('ยอดเงิน ฿${balance.toStringAsFixed(2)} · คงเหลือหลังหัก ', 'Balance ฿${balance.toStringAsFixed(2)} · after payment '),
                ),
                TextSpan(
                  text: '฿${after.toStringAsFixed(2)}',
                  style: TextStyle(fontWeight: FontWeight.w700, color: after < 0 ? AppConstants.errorColor : tk.ink),
                ),
              ]),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: tk.text2, fontFeatures: AppText.tabular),
            );
          },
        ),
        PrimaryButton(
          label: t.translate('ชำระเงินและเริ่มซัก · ฿${widget.price}', 'Pay & start · ฿${widget.price}'),
          onPressed: () => _onStartPressed(t),
        ),
      ]),
      children: [
        _fadeIn(
          // 14/14b: ราคา · ความจุ · ตำแหน่ง (เวลาซักอยู่บน Hero แล้ว)
          StatGrid(items: [
            StatItem(t.translate('ราคา', 'Price'), '฿${widget.price}'),
            StatItem(t.translate('ความจุ', 'Capacity'), _capacityLabel(t)),
            StatItem(t.translate('ตำแหน่ง', 'Location'), widget.location.isEmpty ? '-' : widget.location),
          ]),
          0,
        ),
        // 👕 เครื่องว่าง/ซักเสร็จแล้ว แต่ยังมีผ้าอยู่
        Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: ClothesInsideBanner(washerId: widget.washerId)),
        const SizedBox(height: 14),
        _fadeIn(_buildTimeline(t), 100),
      ],
    );
  }

  // ---------------------------------------------------------------
  // 15 · กำลังซัก
  // ---------------------------------------------------------------
  Widget _buildWashing(AppProvider t) {
    double progress = _totalSeconds > 0 ? (1 - (_remainingSeconds / _totalSeconds)) : 0.0;
    progress = progress.clamp(0.0, 1.0);
    final dormName = _dormName.isNotEmpty ? _dormName : widget.location;
    return HeroPage(
      heroHeight: 470,
      overlap: 44,
      hero: Column(
        children: [
          _topBar(t),
          const SizedBox(height: 12),
          const StepBar4(current: 3),
          const SizedBox(height: 14),
          HeroChip(t.translate('กำลังซัก', 'Washing'), dotColor: AppColors.heroDot),
          const SizedBox(height: 18),
          HeroRing(
            progress: progress,
            topLabel: t.translate('เหลือเวลา', 'Time left'),
            time: _formatTime(_remainingSeconds),
            bottomLabel: t.translate('เสร็จประมาณ ${_atLabel(t, _finish)}', 'Done ~${_atLabel(t, _finish)}'),
          ),
        ],
      ),
      bottom: BottomCta(children: [
        OutlineCtaButton(
          label: t.translate('กลับหน้าแรก', 'Back to home'),
          onPressed: () => Navigator.pushAndRemoveUntil(context, fadeRoute(const HomeScreen()), (route) => false),
        ),
        InlineLinkButton(
          prefix: t.translate('พบปัญหากับเครื่องนี้? ', 'Problem with this machine? '),
          link: t.translate('แจ้งปัญหา', 'Report it'),
          onPressed: _openReport,
        ),
      ]),
      children: [
        StatGrid(items: [
          StatItem(t.translate('ราคา', 'Price'), '฿${widget.price}'),
          StatItem(t.translate('เวลาซัก', 'Duration'), _minutesLabel(t)),
          StatItem(t.translate('ความจุ', 'Capacity'), _capacityLabel(t)),
          StatItem(t.translate('หอพัก', 'Dorm'), dormName.isEmpty ? '-' : dormName),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
          child: Column(
            children: [
              InfoLine(Icons.check_rounded, t.translate('ไปทำอย่างอื่นได้เลย ไม่ต้องรอหน้าเครื่อง', 'Feel free to leave — no need to wait here'),
                  iconColor: context.sak.isDark ? context.sak.tone(StatusTone.free).foreground : AppColors.success),
              InfoLine(
                Icons.notifications_none_rounded,
                t.translate('เราจะแจ้งเตือนก่อนซักเสร็จ ${AppConstants.durationLabel(AppConstants.notifyAhead)}',
                    "We'll notify you ${AppConstants.durationLabel(AppConstants.notifyAhead, thai: false)} before it's done"),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------
  // 16 · ซักเสร็จ — ผ้าในเครื่องตอนนี้ (load cell เดิม · ไม่แสดงตัวเลข)
  // ---------------------------------------------------------------
  Widget _buildDone(AppProvider t) {
    final pickupBy = _doneAt!.add(AppConstants.clothesRemoveGrace);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _washerDocStream,
      builder: (context, snap) {
        final w = snap.data?.data();
        final busyAgain = w != null && AppConstants.washerStatusOf(w['Washer_status']) == AppConstants.washerBusy;
        final hasClothes = w == null ? true : (w['Clothes_detected'] == true && !busyAgain);
        return HeroPage(
          heroHeight: 400,
          overlap: 40,
          hero: Column(
            children: [
              _topBar(t),
              const SizedBox(height: 14),
              HeroChip(t.translate('ซักเสร็จแล้ว', 'Wash complete'), dotColor: AppColors.heroDot),
              const SizedBox(height: 14),
              Mascot(pose: MascotPose.happy, size: 140, semanticLabel: t.translate('แรคคูนถือผ้าพับ', 'Raccoon holding folded laundry')),
              const SizedBox(height: 12),
              Text(t.translate('ผ้าสะอาดแล้ว! มารับได้เลย', 'All clean! Come pick it up'),
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white)),
              const SizedBox(height: 4),
              SecondTicker(
                until: pickupBy,
                builder: (_, now) {
                  final left = pickupBy.difference(now).inSeconds;
                  return Text.rich(
                    TextSpan(children: [
                      TextSpan(text: t.translate('เอาผ้าออกภายใน ', 'Take it out within ')),
                      TextSpan(
                        text: formatMmss(left < 0 ? 0 : left),
                        style: const TextStyle(color: AppColors.warm, fontWeight: FontWeight.w700, fontFeatures: AppText.tabular),
                      ),
                    ]),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted),
                  );
                },
              ),
            ],
          ),
          bottom: BottomCta(children: [
            OutlineCtaButton(
              label: t.translate('กลับหน้าแรก', 'Back to home'),
              onPressed: () => Navigator.pushAndRemoveUntil(context, fadeRoute(const HomeScreen()), (route) => false),
            ),
            InlineLinkButton(
              prefix: t.translate('ผ้าไม่ใช่ของคุณ? ', 'Not your laundry? '),
              link: t.translate('แจ้งปัญหา', 'Report it'),
              onPressed: _openReport,
            ),
          ]),
          children: [
            _ClothesNowCard(t: t, hasClothes: hasClothes),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(t.translate('สถานะที่จะเห็น', 'What you will see'),
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.sak.text2)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: _ClothesLegend(t: t, hasClothes: true)),
                      const SizedBox(width: 10),
                      Expanded(child: _ClothesLegend(t: t, hasClothes: false)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  InfoLine(
                    Icons.schedule_rounded,
                    t.translate('ถ้าเกิน ${DateFormat('HH:mm').format(pickupBy)} น. คิวถัดไปจะเริ่มนับเวลา และจะเห็นว่ามีผ้าค้างอยู่',
                        'After ${DateFormat('HH:mm').format(pickupBy)} the next person starts their turn and sees laundry left inside'),
                    iconColor: context.sak.isDark ? context.sak.tone(StatusTone.warn).foreground : AppColors.onHighlight,
                  ),
                ],
              ),
            ),
          ],
        );
      },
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
    final tk = context.sak;
    return Scaffold(
      backgroundColor: tk.background,
      body: Padding(
        key: const ValueKey('starting'),
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SakArt.washer(size: 72, water: true),
            const SizedBox(height: 20),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (child, animation) => ScaleTransition(
                scale: Tween(begin: 0.7, end: 1.0).animate(animation),
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: Text(
                '$_startCountdown',
                key: ValueKey(_startCountdown),
                style: TextStyle(fontSize: 64, fontWeight: FontWeight.w700, color: tk.primaryText, fontFeatures: AppText.tabular),
              ),
            ),
            const SizedBox(height: 20),
            _buildProgressBar((5 - _startCountdown) / 5, tk.primaryText),
            const SizedBox(height: 28),
            Text(
              appProvider.translate('กำลังเริ่มเครื่อง', 'Starting the machine'),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: tk.ink),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              appProvider.translate('กำลังส่งคำสั่งไปยังเครื่องซักผ้า กรุณารอสักครู่', 'Sending the start command to the machine. Please wait.'),
              style: TextStyle(fontSize: 14, color: tk.text2, height: 1.5),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 60),
          ],
        ),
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
          backgroundColor: context.sak.soft,
          valueColor: AlwaysStoppedAnimation<Color>(color),
        ),
      ),
    );
  }

  // ---------- ลำดับเหตุการณ์ (ถ้าเริ่มตอนนี้) — 3 จุด ----------
  Widget _buildTimeline(AppProvider t) {
    Widget card(DateTime now) {
      final hm = DateFormat('HH:mm');
      final finish = now.add(Duration(seconds: _totalSeconds));
      final pickupBy = finish.add(AppConstants.clothesRemoveGrace);
      final aheadLabel = AppConstants.durationLabel(AppConstants.notifyAhead, thai: t.language == 'th');
      final graceLabel = AppConstants.durationLabel(AppConstants.clothesRemoveGrace, thai: t.language == 'th');
      return SoftCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CardTitle(t.translate('ถ้าเริ่มตอนนี้', 'If you start now')),
            const SizedBox(height: 14),
            _TimelineRow(
              state: _StepState.current,
              time: t.translate('ตอนนี้', 'Now'),
              label: t.translate('เริ่มซัก', 'Start'),
              sub: t.translate('หักเงิน ฿${widget.price} จากวอลเล็ต', '฿${widget.price} from your wallet'),
            ),
            _TimelineRow(
              state: _StepState.pending,
              time: hm.format(finish),
              label: t.translate('ซักเสร็จ', 'Done'),
              sub: t.translate('แจ้งเตือนล่วงหน้า $aheadLabel', 'Heads-up $aheadLabel before'),
            ),
            _TimelineRow(
              state: _StepState.warm,
              time: hm.format(pickupBy),
              label: t.translate('เอาผ้าออกภายใน $graceLabel', 'Take laundry out within $graceLabel'),
              sub: t.translate('หลังจากนั้นคนต่อไปใช้เครื่องได้', 'After that the next person can use the machine'),
              last: true,
            ),
          ],
        ),
      );
    }

    // เวลาเลื่อนตามนาฬิกา
    return SecondTicker(builder: (_, now) => card(now));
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
      HapticFeedback.mediumImpact();
      _processPaymentAndStart();
    }
  }
}

// ============================================================
// แถวในไทม์ไลน์: เวลา (ซ้าย) · จุด · ข้อความ (mockup 14)
// ============================================================
enum _StepState { current, pending, warm }

class _TimelineRow extends StatelessWidget {
  final _StepState state;
  final String label;
  final String? time;
  final String? sub;
  final bool last;
  const _TimelineRow({required this.state, required this.label, this.time, this.sub, this.last = false});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final Widget marker = switch (state) {
      _StepState.current => Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(color: tk.surface, shape: BoxShape.circle, border: Border.all(color: tk.primaryText, width: 2)),
          alignment: Alignment.center,
          child: Container(width: 8, height: 8, decoration: BoxDecoration(color: tk.primaryText, shape: BoxShape.circle)),
        ),
      _StepState.warm => Container(width: 14, height: 14, decoration: const BoxDecoration(color: AppColors.warm, shape: BoxShape.circle)),
      _StepState.pending => Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(color: tk.surface, shape: BoxShape.circle, border: Border.all(color: tk.ring, width: 2)),
        ),
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 52,
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(time ?? '', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: tk.ink, fontFeatures: AppText.tabular)),
            ),
          ),
          SizedBox(width: 22, child: Padding(padding: const EdgeInsets.only(top: 2), child: Align(alignment: Alignment.topCenter, child: marker))),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.ink)),
                  if (sub != null) ...[
                    const SizedBox(height: 2),
                    Text(sub!, style: TextStyle(fontSize: 12.5, color: tk.text2)),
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

/// 16 · การ์ด "ผ้าในเครื่องตอนนี้" — ขอบเหลือง (ยังมีผ้า) / เขียว (เครื่องว่างแล้ว) · ไม่แสดงตัวเลข
class _ClothesNowCard extends StatelessWidget {
  final AppProvider t;
  final bool hasClothes;
  const _ClothesNowCard({required this.t, required this.hasClothes});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final green = tk.isDark ? tk.tone(StatusTone.free).foreground : AppColors.success;
    final warn = tk.isDark ? tk.tone(StatusTone.warn).foreground : AppColors.onHighlight;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: tk.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: hasClothes ? AppColors.warm : green, width: 2),
          boxShadow: tk.isDark ? null : AppShadow.card,
        ),
        child: Row(
            children: [
              SakArt.washerClothes(hasClothes: hasClothes, size: 64),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.translate('ผ้าในเครื่องตอนนี้', 'Laundry in the machine now'),
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tk.text2)),
                    const SizedBox(height: 2),
                    Text(
                      hasClothes ? t.translate('ยังมีผ้าอยู่', 'Still inside') : t.translate('เครื่องว่างแล้ว', 'Machine is empty'),
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: hasClothes ? warn : green),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasClothes
                          ? t.translate('เอาผ้าออกแล้ว ระบบจะรู้เองและปิดคิวให้ ไม่ต้องกดอะไร', "Once you take it out we'll know and close your turn — no tap needed")
                          : t.translate('ปิดคิวให้แล้ว ขอบคุณที่ใช้บริการ', 'Your turn is closed. Thanks!'),
                      style: TextStyle(fontSize: 12.5, color: tk.text2, height: 1.45),
                    ),
                  ],
                ),
              ),
            ],
          ),
      ),
    ).animate(key: ValueKey(hasClothes)).fadeIn(duration: 250.ms);
  }
}

/// ตัวอย่างสถานะ 2 แบบ (ยังมีผ้าอยู่ / เครื่องว่างแล้ว)
class _ClothesLegend extends StatelessWidget {
  final AppProvider t;
  final bool hasClothes;
  const _ClothesLegend({required this.t, required this.hasClothes});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final tone = tk.tone(hasClothes ? StatusTone.warn : StatusTone.free);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: tone.background, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          SakArt.washerClothes(hasClothes: hasClothes, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(hasClothes ? t.translate('ยังมีผ้าอยู่', 'Still inside') : t.translate('เครื่องว่างแล้ว', 'Empty'),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: tone.foreground)),
                Text(hasClothes ? t.translate('รอเอาออก', 'Waiting') : t.translate('ปิดคิวให้แล้ว', 'Turn closed'),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: tone.foreground)),
              ],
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
