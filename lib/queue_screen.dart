import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'animations.dart';
import 'app_provider.dart';
import 'constants.dart';
import 'dorm_booking_service.dart';
import 'dorm_booking_ui.dart';
import 'laundry_sensor_screen.dart';
import 'queue_service.dart';
import 'sensor_service.dart';
import 'ui_kit.dart';
import 'ui_tokens.dart';
import 'usage_limit.dart';
import 'wash_screen.dart';

/// คิวของเครื่องซักผ้า 1 เครื่อง (ดีไซน์ Clean & Soft)
/// Firestore: WASHER/{id}/QUEUE/{uid}  (ดูกติกาใน Firebase_Structure)
///
/// โครงหน้าจอ (บนลงล่าง)
///   1. แถบบน — ย้อนกลับ · "คิว · ชื่อเครื่อง ▾" (สลับเครื่องเมื่อมีหลายคิว) · ช่วยเหลือ
///   2. "ขั้นที่ N จาก 4" + ขั้นที่ผ่านแล้ว (จองคิวแล้ว / รอคิวเสร็จ พร้อมเวลา)
///   3. การ์ดขั้นปัจจุบัน (กรมท่า) — รอคิว / ถึงคิว (ขอบเหลือง + นับถอยหลัง) / พักเครื่อง / ว่าง
///   4. ผ้าในเครื่อง (load cell)
///   5. ปุ่มด้านล่าง — มีเฉพาะปุ่มที่ทำได้ในสถานะนั้น
class QueueScreen extends StatefulWidget {
  final String washerId;
  final String washerName;
  final String dormitoryId;
  final String location;
  final int price;
  final int durationMinutes;

  const QueueScreen({
    super.key,
    required this.washerId,
    required this.washerName,
    required this.dormitoryId,
    required this.location,
    required this.price,
    this.durationMinutes = 30,
  });

  @override
  State<QueueScreen> createState() => _QueueScreenState();
}

/// สถานะของผู้ใช้เทียบกับเครื่องนี้ (ใช้เลือกข้อความ / ปุ่ม)

/// สถานะของผู้ใช้เทียบกับเครื่องนี้ (ใช้เลือกข้อความ / ปุ่ม)
enum _Mode {
  unavailable, // ปิดปรับปรุง / ออฟไลน์
  free, // เครื่องว่าง ไม่มีคิว
  canJoin, // จองคิวได้
  full, // คิวเต็ม
  waiting, // อยู่ในคิว ยังไม่ใช่คิวแรก
  next, // คิวแรก แต่เครื่องยังซักอยู่
  myTurn, // ถึงคิว (ยังไม่เริ่มนับเวลา)
  myTurnTimed, // ถึงคิว + กำลังนับเวลาเข้าใช้งาน
  resting, // ☕ เครื่องพัก (ใช้ต่อเนื่องครบกำหนด) — คิวแรกยังเริ่มไม่ได้
}

class _QueueScreenState extends State<QueueScreen> {
  bool _isJoining = false;
  bool _isLeaving = false;

  // สร้าง stream ครั้งเดียว ไม่ให้ subscribe ใหม่ทุกครั้งที่ rebuild
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _washerStream =
      QueueService.washerRef(widget.washerId).snapshots();
  late final Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _queueStream =
      QueueService.watchQueue(widget.washerId).asBroadcastStream();
  late final Stream<LiveSensorData> _sensorStream = SensorService.watch(widget.washerId).asBroadcastStream();
  late final Future<double?> _capacity = _loadCapacity();

  String get _turnTh => AppConstants.durationLabel(AppConstants.queueTurn);
  String get _turnEn => AppConstants.durationLabel(AppConstants.queueTurn, thai: false);
  static final _hm = DateFormat('HH:mm');

  /// ความจุเครื่อง (kg) จาก WASHER_TYPE — ใช้กับแถบน้ำหนักผ้า
  Future<double?> _loadCapacity() async {
    try {
      final w = await QueueService.washerRef(widget.washerId).get();
      final typeId = w.data()?['Washer_Type_ID'] as String?;
      if (typeId == null || typeId.isEmpty) return null;
      final t = await FirebaseFirestore.instance.collection(AppConstants.colWasherType).doc(typeId).get();
      return (t.data()?['Capacity_kg'] as num?)?.toDouble();
    } catch (_) {
      return null;
    }
  }

  void _snack(String text, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
  }

  // ============================================================
  // Actions
  // ============================================================
  /// จองคิวระดับหอ — ระบบเลือกเครื่องให้ (อาจไม่ใช่เครื่องนี้ถ้ามีเครื่องที่ได้ซักเร็วกว่า)
  Future<void> _openBooking() async {
    if (_isJoining) return;
    setState(() => _isJoining = true);
    String dormName = '';
    try {
      final d = await FirebaseFirestore.instance.collection(AppConstants.colDormitory).doc(widget.dormitoryId).get();
      dormName = (d.data()?['Dormitory_name'] as String?) ?? '';
    } catch (_) {}
    if (mounted) setState(() => _isJoining = false);
    if (!mounted) return;
    await showDormBookingSheet(context, dormId: widget.dormitoryId, dormName: dormName);
  }

  Future<void> _confirmLeave(AppProvider t, String docId, int position) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.translate('ยกเลิกคิว?', 'Leave the queue?')),
        content: Text(t.translate(
          'คุณจะเสียคิวที่ $position และต้องจองใหม่ถ้าต้องการใช้เครื่องนี้',
          "You'll lose spot #$position and need to join again to use this machine.",
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t.translate('อยู่ในคิวต่อ', 'Stay'))),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppConstants.errorColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t.translate('ยกเลิกคิว', 'Leave')),
          ),
        ],
      ),
    );
    if (ok != true || _isLeaving) return;
    setState(() => _isLeaving = true);
    try {
      await QueueService.leave(widget.washerId, docId);
      _snack(t.translate('ยกเลิกคิวแล้ว', 'You left the queue'), AppConstants.offlineColor);
    } catch (e) {
      debugPrint('Leave queue error: $e');
      _snack(t.translate('ยกเลิกคิวไม่สำเร็จ', 'Could not leave the queue'), AppConstants.errorColor);
    } finally {
      if (mounted) setState(() => _isLeaving = false);
    }
  }

  void _openWashScreen() {
    Navigator.push(
      context,
      smoothRoute(WashScreen(
        washerId: widget.washerId,
        dormitoryId: widget.dormitoryId,
        washerName: widget.washerName,
        location: widget.location,
        price: widget.price,
        initialStatus: AppConstants.washerReady,
        initialFinishTime: null,
      )),
    );
  }

  void _openSensorScreen() {
    Navigator.push(
      context,
      smoothRoute(LaundrySensorScreen(washerId: widget.washerId, washerName: widget.washerName, location: widget.location)),
    );
  }

  void _showHowItWorks(AppProvider t) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _HowItWorksSheet(t: t, turnTh: _turnTh, turnEn: _turnEn),
    );
  }

  // ============================================================
  // Build
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final t = Provider.of<AppProvider>(context);
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      backgroundColor: UiTokens.backgroundOf(context),
      body: SafeArea(
        bottom: false,
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _washerStream,
          builder: (context, washerSnap) {
            final w = washerSnap.data?.data() ?? {};
            final status = AppConstants.washerStatusOf(w['Washer_status']);
            final finishTime = (w['Washer_finish_time'] as Timestamp?)?.toDate();
            final now = DateTime.now();
            // เลยเวลาซักเสร็จแล้วแต่สถานะยังค้าง (รอ ESP32/แอปปิดรอบ) → ถือว่าว่าง
            final isBusy = status == AppConstants.washerBusy && (finishTime == null || finishTime.isAfter(now));
            final isMaintenance = status == AppConstants.washerMaintenance;
            final clothesDetected = w['Clothes_detected'] == true;
            final lastSeen = w['Washer_last_seen'] as Timestamp?;
            final isOffline = status == AppConstants.washerOffline ||
                (lastSeen != null && now.difference(lastSeen.toDate()).inMinutes >= AppConstants.offlineThresholdMinutes);

            return Column(
              children: [
                _TopBar(
                  washerId: widget.washerId,
                  washerName: widget.washerName,
                  uid: uid,
                  t: t,
                  onHelp: () => _showHowItWorks(t),
                ),
                Expanded(
                  child: StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
                    stream: _queueStream,
                    builder: (context, queueSnap) {
                      if (queueSnap.hasError) {
                        return StateView.error(
                          title: t.translate('โหลดคิวไม่สำเร็จ', 'Failed to load queue'),
                          message: t.translate('ตรวจสอบอินเทอร์เน็ตแล้วลองใหม่อีกครั้ง', 'Check your connection and try again'),
                        );
                      }
                      if (!queueSnap.hasData || !washerSnap.hasData) return const AppLoadingView();

                      final docs = queueSnap.data!;
                      final myIndex = docs.indexWhere((d) => d.data()['Queue_User_ID'] == uid);
                      final myEntry = myIndex >= 0 ? docs[myIndex] : null;
                      final myPosition = myIndex + 1;
                      final myData = myEntry?.data();
                      final myCreated = (myData?['Queue_created_at'] as Timestamp?)?.toDate();
                      final myTurnStarted = (myData?['Queue_turn_started_at'] as Timestamp?)?.toDate();
                      final myExpiresAt = (myData?['Queue_expires_at'] as Timestamp?)?.toDate();
                      final myActive =
                          AppConstants.queueStatusOf(myData?['Queue_status']) == AppConstants.queueActive && myExpiresAt != null;
                      final isFull = docs.length >= AppConstants.maxQueuePerWasher;

                      // ☕ พักเครื่อง + เวลาที่แต่ละคิวจะได้ซัก (รวมช่วงพักแล้ว) — lib/usage_limit.dart
                      final restUntil = (!isBusy && !isMaintenance && !isOffline) ? UsageLimit.restingUntil(w, now) : null;
                      final slots = UsageLimit.project(w, docs.length + 1, now);
                      final myIdx = myEntry != null ? myIndex : docs.length;
                      final mySlot = slots[myIdx];
                      final restAhead = restUntil != null || slots.take(myIdx + 1).any((x) => x.restBefore);

                      final _Mode mode;
                      if (isMaintenance || isOffline) {
                        mode = _Mode.unavailable;
                      } else if (restUntil != null && (myEntry == null ? docs.isEmpty : (myPosition == 1 && !myActive))) {
                        mode = _Mode.resting;
                      } else if (myEntry != null) {
                        if (myPosition == 1 && !isBusy) {
                          mode = myActive ? _Mode.myTurnTimed : _Mode.myTurn;
                        } else {
                          mode = myPosition == 1 ? _Mode.next : _Mode.waiting;
                        }
                      } else if (docs.isEmpty && !isBusy) {
                        mode = _Mode.free;
                      } else {
                        mode = isFull ? _Mode.full : _Mode.canJoin;
                      }

                      final booked = myEntry != null;
                      final turn = mode == _Mode.myTurn || mode == _Mode.myTurnTimed;
                      final step = turn ? 3 : (booked ? 2 : 1);

                      return Column(
                        children: [
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                              physics: const BouncingScrollPhysics(),
                              children: [
                                Text(
                                  t.translate('ขั้นที่ $step จาก 4', 'Step $step of 4'),
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: UiTokens.mutedOf(context)),
                                ),
                                const SizedBox(height: 10),
                                if (booked) _DoneStep(label: t.translate('จองคิวแล้ว', 'Booked'), time: myCreated),
                                if (turn) _DoneStep(label: t.translate('รอคิวเสร็จ', 'Wait complete'), time: myTurnStarted ?? myCreated),
                                _buildStageCard(
                                  t,
                                  mode,
                                  position: myPosition,
                                  queueLength: docs.length,
                                  isBusy: isBusy,
                                  isMaintenance: isMaintenance,
                                  finishTime: isBusy ? finishTime : null,
                                  created: myCreated,
                                  expiresAt: myExpiresAt,
                                  etaAt: mySlot.start,
                                  restAhead: restAhead,
                                  restUntil: restUntil,
                                  hasEntry: booked,
                                ),
                                const SizedBox(height: 10),
                                Center(
                                  child: Text(
                                    _nextHint(t, mode, step),
                                    style: TextStyle(fontSize: 13, color: UiTokens.mutedOf(context)),
                                  ),
                                ),
                                const SizedBox(height: 20),
                                _ClothesCard(
                                  stream: _sensorStream,
                                  capacity: _capacity,
                                  isBusy: isBusy,
                                  clothesDetected: clothesDetected,
                                  t: t,
                                  onTap: _openSensorScreen,
                                ),
                              ],
                            ),
                          ),
                          _buildBottomBar(t, mode, myEntry: myEntry, myPosition: myPosition, restUntil: restUntil, expiresAt: myExpiresAt),
                        ],
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  String _nextHint(AppProvider t, _Mode mode, int step) {
    switch (mode) {
      case _Mode.free:
        return t.translate('เริ่มซักได้ทันที หรือจองไว้ก่อน', 'Start now or reserve it');
      case _Mode.unavailable:
        return t.translate('ลองเครื่องอื่นในหอนี้', 'Try another machine in this dorm');
      default:
        if (step == 1) return t.translate('ถัดไป: รอคิว → ถึงคิว → ซัก', 'Next: wait → your turn → wash');
        if (step == 2) return t.translate('ถัดไป: ถึงคิว → ซัก', 'Next: your turn → wash');
        return t.translate('ถัดไป: ซัก', 'Next: wash');
    }
  }

  // ------------------------------------------------------------
  // การ์ดขั้นปัจจุบัน (กรมท่า) + การ์ดขั้นถัดไปซ้อนด้านล่าง
  // ------------------------------------------------------------
  Widget _buildStageCard(
    AppProvider t,
    _Mode mode, {
    required int position,
    required int queueLength,
    required bool isBusy,
    required bool isMaintenance,
    required DateTime? finishTime,
    required DateTime? created,
    required DateTime? expiresAt,
    required DateTime etaAt,
    required bool restAhead,
    required DateTime? restUntil,
    required bool hasEntry,
  }) {
    const white = Colors.white;
    const muted = UiTokens.onNavyMuted;
    final etaTh = '${_hm.format(etaAt)} น.';
    final etaEn = _hm.format(etaAt);
    final maxTh = AppConstants.durationLabel(AppConstants.maxContinuous);
    final maxEn = AppConstants.durationLabel(AppConstants.maxContinuous, thai: false);
    final restTh = AppConstants.durationLabel(AppConstants.rest);
    final restEn = AppConstants.durationLabel(AppConstants.rest, thai: false);
    final restNote = t.translate('รวมเวลาพักเครื่อง $restTh แล้ว (ใช้ต่อเนื่องได้ไม่เกิน $maxTh)',
        'Includes a $restEn machine rest (max $maxEn continuous use)');

    // ชิปสถานะเครื่อง
    Widget machineChip() {
      if (isBusy) {
        return StatusChip(
          label: t.translate('เครื่องกำลังซัก', 'Washing'),
          icon: Icons.autorenew_rounded,
          background: UiTokens.infoChipBg,
          foreground: UiTokens.infoChipText,
        );
      }
      if (restUntil != null) {
        return StatusChip(
          label: t.translate('เครื่องพัก', 'Resting'),
          icon: Icons.coffee_rounded,
          background: UiTokens.restChipBg,
          foreground: UiTokens.rest,
        );
      }
      return StatusChip(
        label: t.translate('เครื่องว่าง', 'Free'),
        dot: true,
        background: UiTokens.successChipBg,
        foreground: UiTokens.successText,
      );
    }

    Widget label(String s) => Text(s, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: muted));
    Widget note(IconData icon, String s) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: muted),
            const SizedBox(width: 8),
            Expanded(child: Text(s, style: const TextStyle(fontSize: 13, height: 1.4, color: white))),
          ],
        );

    // ตัวเลขซ้าย | ข้อมูลขวา (แบบในดีไซน์ "รอคิว")
    Widget split({
      required String leftLabel,
      required String leftValue,
      String? leftUnit,
      required String rightLabel,
      required String rightValue,
      String? rightSub,
    }) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label(leftLabel),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(leftValue, style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w700, height: 1.1, color: white)),
                    if (leftUnit != null) ...[
                      const SizedBox(width: 4),
                      Text(leftUnit, style: const TextStyle(fontSize: 15, color: muted)),
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(width: 20),
            Container(width: 1, color: UiTokens.onNavyTrack),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  label(rightLabel),
                  const SizedBox(height: 2),
                  Text(rightValue, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, height: 1.2, color: white)),
                  if (rightSub != null) ...[
                    const SizedBox(height: 4),
                    Text(rightSub, style: const TextStyle(fontSize: 13, color: muted)),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    // นับถอยหลังตัวใหญ่ตรงกลาง
    Widget bigCountdown(String caption, DateTime until, {VoidCallback? onDone}) => Ticker(
          until: until,
          onDone: onDone,
          builder: (context, now) => Center(
            child: Column(
              children: [
                Text(caption, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: muted)),
                Text(
                  UiTokens.mmss(until.difference(now).inSeconds),
                  style: const TextStyle(
                    fontSize: 64,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                    color: white,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        );

    double ratio(DateTime? from, DateTime to, DateTime now) {
      if (from == null) return 0;
      final total = to.difference(from).inSeconds;
      if (total <= 0) return 1;
      return now.difference(from).inSeconds / total;
    }

    final String header;
    final Widget chip;
    final children = <Widget>[];
    var highlight = false; // ขอบเหลือง "ถึงคิว"
    var bigTitle = false; // หัวข้อตัวใหญ่ (ถึงคิว)

    switch (mode) {
      case _Mode.waiting:
      case _Mode.next:
        header = t.translate('รอคิว', 'In queue');
        chip = machineChip();
        children.addAll([
          split(
            leftLabel: t.translate('คิวของคุณ', 'Your spot'),
            leftValue: '$position',
            rightLabel: t.translate('ซักได้ประมาณ', 'Wash around'),
            rightValue: t.translate(etaTh, etaEn),
            rightSub: position > 1
                ? t.translate('อีก ${position - 1} คิวก่อนถึงคุณ', '${position - 1} ahead of you')
                : t.translate('คุณเป็นคิวถัดไป', "You're next"),
          ),
          const SizedBox(height: 18),
          Ticker(builder: (_, now) => SoftProgressBar(value: ratio(created, etaAt, now))),
          const SizedBox(height: 14),
          note(Icons.notifications_none_rounded,
              restAhead ? restNote : t.translate('ไม่ต้องรอหน้าเครื่อง เราจะแจ้งเตือนเมื่อถึงคิว', "No need to wait here. We'll notify you")),
        ]);
        break;

      case _Mode.myTurnTimed:
      case _Mode.myTurn:
        header = t.translate('ถึงคิวของคุณแล้ว!', "It's your turn!");
        bigTitle = true;
        highlight = true;
        chip = StatusChip(
          label: t.translate('ถึงคิวคุณ', 'Your turn'),
          icon: Icons.notifications_none_rounded,
          background: UiTokens.turnChipBg,
          foreground: UiTokens.turnChipText,
        );
        if (mode == _Mode.myTurnTimed && expiresAt != null) {
          final total = AppConstants.queueTurn.inSeconds;
          children.addAll([
            bigCountdown(t.translate('เหลือเวลาเริ่มซัก', 'Time left to start'), expiresAt),
            const SizedBox(height: 16),
            Ticker(builder: (_, now) => SoftProgressBar(value: expiresAt.difference(now).inSeconds / total)),
            const SizedBox(height: 14),
            Text(
              t.translate(
                'ไปที่${widget.washerName} แล้วกด "เริ่มซักผ้า" · ไม่เริ่มภายใน ${_hm.format(expiresAt)} น. คิวจะส่งต่อ',
                'Go to ${widget.washerName} and tap "Start washing" · if not started by ${_hm.format(expiresAt)}, your spot passes on',
              ),
              style: const TextStyle(fontSize: 13, height: 1.4, color: white),
            ),
          ]);
        } else {
          children.add(note(
            Icons.touch_app_outlined,
            t.translate('ไปที่${widget.washerName} แล้วกด "เริ่มซักผ้า" ได้เลย', 'Go to ${widget.washerName} and tap "Start washing"'),
          ));
        }
        break;

      case _Mode.resting:
        final ru = restUntil ?? DateTime.now();
        header = t.translate('เครื่องกำลังพัก', 'Machine resting');
        chip = machineChip();
        children.addAll([
          bigCountdown(t.translate('ใช้ได้อีกครั้งใน', 'Available again in'), ru, onDone: () {
            if (mounted) setState(() {});
          }),
          const SizedBox(height: 16),
          Ticker(builder: (_, now) => SoftProgressBar(value: 1 - ru.difference(now).inSeconds / AppConstants.rest.inSeconds)),
          const SizedBox(height: 14),
          note(Icons.coffee_outlined,
              t.translate('ใช้งานต่อเนื่องครบ $maxTh แล้ว ต้องพักถึง ${_hm.format(ru)} น.', 'Used for $maxEn straight. Resting until ${_hm.format(ru)}')),
          const SizedBox(height: 8),
          note(
            Icons.notifications_none_rounded,
            hasEntry
                ? t.translate('คุณเป็นคิวแรก พักเสร็จเราจะแจ้งเตือน แล้วมีเวลา $_turnTh เริ่มซัก',
                    "You're first. We'll notify you, then you have $_turnEn to start")
                : t.translate('จองไว้ก่อนได้ พักเสร็จระบบจะเรียกคิวแรก', 'You can book now. The first in line is called after the rest'),
          ),
        ]);
        break;

      case _Mode.free:
        header = t.translate('เครื่องว่าง', 'Free to use');
        chip = machineChip();
        children.addAll([
          Text(t.translate('เริ่มซักได้ทันที', 'Start washing now'),
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, height: 1.2, color: white)),
          const SizedBox(height: 6),
          Text('฿${widget.price} · ${t.translate('${widget.durationMinutes} นาที', '${widget.durationMinutes} min')}',
              style: const TextStyle(fontSize: 15, color: muted)),
          const SizedBox(height: 14),
          note(Icons.event_available_outlined,
              t.translate('หรือจองไว้ก่อน แล้วมาเริ่มซักภายใน $_turnTh', 'Or reserve it and start within $_turnEn')),
        ]);
        break;

      case _Mode.canJoin:
        header = t.translate('ยังไม่ได้จองคิว', 'Not in queue');
        chip = machineChip();
        children.addAll([
          split(
            leftLabel: t.translate('รอคิวอยู่', 'Waiting'),
            leftValue: '$queueLength',
            leftUnit: t.translate('คน', 'ppl'),
            rightLabel: t.translate('ถ้าจองตอนนี้ ซักได้ประมาณ', 'Book now, wash around'),
            rightValue: t.translate(etaTh, etaEn),
            rightSub: t.translate('ระบบเลือกเครื่องที่เร็วที่สุดในหอให้', 'We pick the soonest machine'),
          ),
          if (restAhead) ...[const SizedBox(height: 14), note(Icons.coffee_outlined, restNote)],
        ]);
        break;

      case _Mode.full:
        header = t.translate('คิวเต็มแล้ว', 'Queue full');
        chip = StatusChip(
          label: '$queueLength/${AppConstants.maxQueuePerWasher}',
          background: UiTokens.turnChipBg,
          foreground: UiTokens.turnChipText,
        );
        children.addAll([
          Text(t.translate('เครื่องนี้รับได้สูงสุด ${AppConstants.maxQueuePerWasher} คิว', 'Max ${AppConstants.maxQueuePerWasher} people here'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.3, color: white)),
          const SizedBox(height: 14),
          note(Icons.search_rounded, t.translate('กดจองเพื่อให้ระบบหาเครื่องอื่นในหอที่ยังว่าง', 'Book to get another machine in this dorm')),
        ]);
        break;

      case _Mode.unavailable:
        header = isMaintenance ? t.translate('ปิดปรับปรุง', 'Maintenance') : t.translate('ขาดการเชื่อมต่อ', 'Offline');
        chip = StatusChip(
          label: isMaintenance ? t.translate('ปิดปรับปรุง', 'Maintenance') : t.translate('ออฟไลน์', 'Offline'),
          dot: true,
          background: isMaintenance ? UiTokens.greyChipBg : const Color(0xFFFEE2E2),
          foreground: isMaintenance ? UiTokens.text2 : const Color(0xFFB91C1C),
        );
        children.addAll([
          Text(t.translate('ตอนนี้ยังใช้เครื่องนี้ไม่ได้', "This machine can't be used right now"),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.3, color: white)),
          const SizedBox(height: 14),
          note(Icons.info_outline_rounded, t.translate('ลองเครื่องอื่นในหอนี้ หรือแจ้งเจ้าของหอ', 'Try another machine or contact the dorm owner')),
        ]);
        break;
    }

    final card = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: UiTokens.navy,
        borderRadius: BorderRadius.circular(24),
        border: highlight ? Border.all(color: UiTokens.turnYellow, width: 3) : null,
        boxShadow: const [BoxShadow(color: Color(0x33101725), blurRadius: 24, offset: Offset(0, 10))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  header,
                  style: bigTitle
                      ? const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: white)
                      : const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: muted),
                ),
              ),
              chip,
            ],
          ),
          SizedBox(height: bigTitle ? 12 : 18),
          ...children,
        ],
      ),
    );

    // การ์ดขั้นถัดไปซ้อนอยู่ด้านล่าง (ดูเป็นกองการ์ด)
    Widget peek(double inset, double opacity) => Container(
          height: 14,
          margin: EdgeInsets.symmetric(horizontal: inset),
          decoration: BoxDecoration(
            color: UiTokens.surfaceOf(context).withValues(alpha: opacity),
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
            boxShadow: UiTokens.shadow,
          ),
        );

    return Column(
      children: [
        card,
        Transform.translate(offset: const Offset(0, -2), child: peek(20, 0.95)),
        Transform.translate(offset: const Offset(0, -4), child: peek(40, 0.8)),
      ],
    ).animate(key: ValueKey(mode)).fadeIn(duration: 300.ms).slideY(begin: 0.03, end: 0, curve: Curves.easeOutCubic);
  }

  // ------------------------------------------------------------
  // ปุ่มด้านล่าง: แสดงเฉพาะสิ่งที่ทำได้ในสถานะนั้น
  // ------------------------------------------------------------
  Widget _buildBottomBar(
    AppProvider t,
    _Mode mode, {
    required QueryDocumentSnapshot<Map<String, dynamic>>? myEntry,
    required int myPosition,
    DateTime? restUntil,
    DateTime? expiresAt,
  }) {
    final dark = UiTokens.isDark(context);
    Widget? primary;
    Widget? secondary;
    var secondaryHeight = 50.0;

    Widget navy({required String label, IconData? icon, VoidCallback? onPressed, bool busy = false}) => ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: UiTokens.navy,
            foregroundColor: Colors.white,
            disabledBackgroundColor: UiTokens.soft,
            disabledForegroundColor: UiTokens.text3,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, fontFamily: AppConstants.fontFamily),
          ),
          onPressed: busy ? null : onPressed,
          icon: busy
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : Icon(icon ?? Icons.arrow_forward_rounded),
          label: Text(label),
        );
    Widget soft(String label, VoidCallback? onPressed) => TextButton(
          style: TextButton.styleFrom(
            backgroundColor: dark ? Colors.white10 : UiTokens.soft,
            foregroundColor: dark ? Colors.white : UiTokens.navy,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, fontFamily: AppConstants.fontFamily),
          ),
          onPressed: onPressed,
          child: Text(label),
        );
    VoidCallback? leave() => _isLeaving || myEntry == null ? null : () => _confirmLeave(t, myEntry.id, myPosition);
    Widget leaveOutlined() => OutlinedButton(
          style: OutlinedButton.styleFrom(
            backgroundColor: dark ? Colors.transparent : UiTokens.dangerBg,
            foregroundColor: UiTokens.dangerText,
            side: const BorderSide(color: UiTokens.dangerBorder, width: 1.5),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, fontFamily: AppConstants.fontFamily),
          ),
          onPressed: leave(),
          child: Text(t.translate('ยกเลิกคิว', 'Leave queue')),
        );

    switch (mode) {
      case _Mode.myTurnTimed:
      case _Mode.myTurn:
        final until = mode == _Mode.myTurnTimed ? expiresAt : null;
        primary = until == null
            ? navy(label: t.translate('เริ่มซักผ้า', 'Start washing'), icon: Icons.play_arrow_rounded, onPressed: _openWashScreen)
            : Ticker(
                builder: (_, now) {
                  final left = UiTokens.mmss(until.difference(now).inSeconds);
                  return navy(
                    label: t.translate('เริ่มซักผ้า · เหลือ $left', 'Start washing · $left left'),
                    icon: Icons.play_arrow_rounded,
                    onPressed: _openWashScreen,
                  );
                },
              );
        secondary = TextButton(
          style: TextButton.styleFrom(foregroundColor: UiTokens.dangerText),
          onPressed: leave(),
          child: Text(t.translate('ยกเลิกคิว', 'Leave queue')),
        );
        secondaryHeight = 40;
        break;
      case _Mode.waiting:
      case _Mode.next:
        primary = leaveOutlined();
        break;
      case _Mode.resting:
        if (myEntry != null) {
          primary = leaveOutlined();
        } else {
          final at = restUntil != null ? _hm.format(restUntil) : '';
          primary = navy(
            label: t.translate('จองคิว (ซักได้ $at น.)', 'Book (from $at)'),
            icon: Icons.group_add_rounded,
            onPressed: _openBooking,
            busy: _isJoining,
          );
        }
        break;
      case _Mode.free:
        primary = navy(label: t.translate('เริ่มซักผ้าเลย', 'Start washing'), icon: Icons.play_arrow_rounded, onPressed: _openWashScreen);
        secondary = soft(t.translate('จองไว้ก่อน (มาภายใน $_turnTh)', 'Reserve ($_turnEn)'), _isJoining ? null : _openBooking);
        break;
      case _Mode.canJoin:
        primary = navy(label: t.translate('จองคิวซักผ้า', 'Book a washer'), icon: Icons.group_add_rounded, onPressed: _openBooking, busy: _isJoining);
        break;
      case _Mode.full:
        primary = navy(label: t.translate('หาเครื่องอื่นในหอ', 'Find another machine'), icon: Icons.search_rounded, onPressed: _openBooking, busy: _isJoining);
        break;
      case _Mode.unavailable:
        primary = soft(t.translate('กลับ', 'Back'), () => Navigator.maybePop(context));
        break;
    }

    return Container(
      padding: EdgeInsets.fromLTRB(20, 10, 20, MediaQuery.of(context).padding.bottom + 14),
      color: UiTokens.backgroundOf(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: double.infinity, height: 56, child: primary),
          if (secondary != null) ...[
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, height: secondaryHeight, child: secondary),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// แถบบน: ย้อนกลับ · "คิว · ชื่อเครื่อง ▾" (สลับเครื่อง) · ช่วยเหลือ
// ============================================================
class _TopBar extends StatelessWidget {
  final String washerId;
  final String washerName;
  final String? uid;
  final AppProvider t;
  final VoidCallback onHelp;
  const _TopBar({required this.washerId, required this.washerName, required this.uid, required this.t, required this.onHelp});

  Future<void> _openSwitcher(BuildContext context, List<MyQueueRef> refs) async {
    final db = FirebaseFirestore.instance;
    final docs = await Future.wait(refs.map((r) => db.collection(AppConstants.colWasher).doc(r.washerId).get()));
    if (!context.mounted) return;
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: Theme.of(ctx).cardColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(12, 12, 12, MediaQuery.of(ctx).padding.bottom + 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(t.translate('คิวของฉัน', 'My queues'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            ),
            for (var i = 0; i < refs.length; i++)
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                leading: const Icon(Icons.local_laundry_service_rounded, color: UiTokens.accent),
                title: Text((docs[i].data()?['Washer_name'] as String?) ?? 'เครื่องซักผ้า'),
                subtitle: Text((docs[i].data()?['Washer_location'] as String?) ?? ''),
                trailing: refs[i].washerId == washerId ? const Icon(Icons.check_rounded, color: UiTokens.accent) : null,
                onTap: () => Navigator.pop(ctx, i),
              ),
          ],
        ),
      ),
    );
    if (picked == null || refs[picked].washerId == washerId || !context.mounted) return;
    final w = docs[picked].data() ?? const {};
    final duration = AppConstants.washDurationSeconds(w['Washer_duration']);
    Navigator.pushReplacement(
      context,
      smoothRoute(QueueScreen(
        washerId: refs[picked].washerId,
        washerName: (w['Washer_name'] as String?) ?? 'เครื่องซักผ้า',
        dormitoryId: refs[picked].dormId,
        location: (w['Washer_location'] as String?) ?? '',
        price: int.tryParse(w['Washer_price']?.toString() ?? '') ?? 0,
        durationMinutes: (duration / 60).ceil(),
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = Text(
      t.translate('คิว · $washerName', 'Queue · $washerName'),
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      overflow: TextOverflow.ellipsis,
    );
    final id = uid;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        children: [
          RoundIconButton(
            icon: Icons.chevron_left_rounded,
            tooltip: t.translate('ย้อนกลับ', 'Back'),
            onPressed: () => Navigator.maybePop(context),
          ),
          Expanded(
            child: Center(
              child: id == null
                  ? title
                  : StreamBuilder<List<MyQueueRef>>(
                      stream: DormBookingService.watchMyQueues(id),
                      builder: (context, snap) {
                        final refs = snap.data ?? const <MyQueueRef>[];
                        final canSwitch = refs.length > 1 && refs.any((r) => r.washerId == washerId);
                        if (!canSwitch) return title;
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _openSwitcher(context, refs),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(child: title),
                                const SizedBox(width: 4),
                                const Icon(Icons.keyboard_arrow_down_rounded, color: UiTokens.accent),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
          RoundIconButton(icon: Icons.help_outline_rounded, tooltip: t.translate('คิวทำงานยังไง', 'How it works'), onPressed: onHelp),
        ],
      ),
    );
  }
}

// ============================================================
// ขั้นที่ผ่านแล้ว (การ์ดเล็ก ✓ + เวลา)
// ============================================================
class _DoneStep extends StatelessWidget {
  final String label;
  final DateTime? time;
  const _DoneStep({required this.label, required this.time});

  @override
  Widget build(BuildContext context) {
    final at = time;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: UiTokens.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        boxShadow: UiTokens.shadow,
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: const BoxDecoration(color: UiTokens.accent, shape: BoxShape.circle),
            child: const Icon(Icons.check_rounded, size: 18, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
          if (at != null) Text('${DateFormat('HH:mm').format(at)} น.', style: TextStyle(fontSize: 14, color: UiTokens.mutedOf(context))),
        ],
      ),
    );
  }
}

// ============================================================
// ผ้าในเครื่อง (load cell · RTDB)
// ============================================================
class _ClothesCard extends StatelessWidget {
  final Stream<LiveSensorData> stream;
  final Future<double?> capacity;
  final bool isBusy;
  final bool clothesDetected;
  final AppProvider t;
  final VoidCallback onTap;
  const _ClothesCard({
    required this.stream,
    required this.capacity,
    required this.isBusy,
    required this.clothesDetected,
    required this.t,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<LiveSensorData>(
      stream: stream,
      builder: (context, snap) {
        final data = snap.data ?? LiveSensorData.empty;
        final live = !data.isStale && data.hasLoadCell;
        final kg = live ? data.weightKg : null;
        final hasClothes = live ? data.hasClothes : clothesDetected;
        final showWeight = isBusy && kg != null;
        final warn = !isBusy && hasClothes;

        Widget content;
        if (showWeight && kg != null) {
          // กำลังซัก: น้ำหนักผ้าเทียบความจุเครื่อง
          content = FutureBuilder<double?>(
            future: capacity,
            builder: (context, capSnap) {
              final cap = capSnap.data;
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(t.translate('ผ้าในเครื่อง', 'Laundry in drum'),
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                      Text.rich(TextSpan(children: [
                        TextSpan(text: kg.toStringAsFixed(1), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                        TextSpan(
                          text: cap != null ? ' / ${cap.toStringAsFixed(0)} กก.' : ' กก.',
                          style: TextStyle(fontSize: 14, color: UiTokens.mutedOf(context)),
                        ),
                      ])),
                    ],
                  ),
                  if (cap != null && cap > 0) ...[
                    const SizedBox(height: 14),
                    SoftProgressBar(
                      value: kg / cap,
                      track: UiTokens.isDark(context) ? Colors.white12 : UiTokens.divider,
                      fill: UiTokens.accent,
                    ),
                  ],
                ],
              );
            },
          );
        } else {
          final String title;
          final String sub;
          if (warn) {
            title = t.translate('ตอนนี้มีผ้าอยู่ในเครื่อง${kg != null ? ' · ${AppConstants.weightLabel(kg)}' : ''}',
                'Laundry inside${kg != null ? ' · ${AppConstants.weightLabel(kg, thai: false)}' : ''}');
            sub = t.translate('ไม่ล็อกเครื่อง เริ่มซักได้ตามปกติ', 'Not locked. You can still start');
          } else if (isBusy) {
            title = t.translate('กำลังซักอยู่', 'Washing');
            sub = t.translate('ระบบจะตรวจผ้าค้างให้อัตโนมัติเมื่อซักเสร็จ', 'Checked automatically when the cycle ends');
          } else if (!data.hasData || !data.hasLoadCell) {
            title = t.translate('ยังไม่มีข้อมูลเซนเซอร์น้ำหนัก', 'No weight sensor data');
            sub = t.translate('กดเพื่อดูค่าไฟและน้ำ', 'Tap to see current and water flow');
          } else {
            title = t.translate('ไม่มีผ้าในเครื่อง', 'Drum is empty');
            sub = t.translate('พร้อมให้คนถัดไปใช้งาน', 'Ready for the next person');
          }
          content = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(sub, style: TextStyle(fontSize: 13, color: UiTokens.mutedOf(context))),
            ],
          );
        }

        return Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), boxShadow: UiTokens.shadow),
          child: Material(
            color: UiTokens.surfaceOf(context),
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  crossAxisAlignment: showWeight ? CrossAxisAlignment.start : CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: warn ? UiTokens.turnChipBg : (UiTokens.isDark(context) ? Colors.white10 : UiTokens.soft),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(Icons.checkroom_rounded, color: warn ? UiTokens.turnChipText : UiTokens.accent),
                    ),
                    const SizedBox(width: 14),
                    Expanded(child: content),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ============================================================
// Bottom sheet "คิวทำงานยังไง"
// ============================================================
class _HowItWorksSheet extends StatelessWidget {
  final AppProvider t;
  final String turnTh;
  final String turnEn;
  const _HowItWorksSheet({required this.t, required this.turnTh, required this.turnEn});

  @override
  Widget build(BuildContext context) {
    final steps = [
      (
        Icons.group_add_rounded,
        t.translate('จองคิว', 'Join'),
        t.translate('จองที่หอพัก ระบบเลือกเครื่องที่ได้ซักเร็วที่สุดให้ จองได้หลายเครื่องตามจำนวนเครื่องในหอ (สูงสุด ${AppConstants.maxQueuePerWasher} คิวต่อเครื่อง)',
            'Book at the dorm and we pick the soonest machine. You can hold one spot per machine (max ${AppConstants.maxQueuePerWasher} per machine).'),
      ),
      (
        Icons.hourglass_top_rounded,
        t.translate('รอคิว', 'Wait'),
        t.translate('ไม่ต้องรอหน้าเครื่อง ระบบจะแจ้งเตือนเมื่อถึงคิวของคุณ', "No need to wait at the machine. We'll notify you."),
      ),
      (
        Icons.notifications_active_rounded,
        t.translate('ถึงคิว', 'Your turn'),
        t.translate('เมื่อรอบก่อนซักเสร็จและนำผ้าออกแล้ว คุณมีเวลา $turnTh ในการเริ่มซัก',
            'After the previous cycle ends and the drum is emptied, you have $turnEn to start.'),
      ),
      (
        Icons.local_laundry_service_rounded,
        t.translate('เริ่มซัก', 'Wash'),
        t.translate('กด "เริ่มซักผ้า" แล้วชำระเงิน คิวของคุณจะถูกใช้ทันที', 'Tap "Start washing" and pay. Your spot is used.'),
      ),
    ];

    return _SheetFrame(
      children: [
        Text(t.translate('คิวทำงานยังไง', 'How the queue works'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 18),
        for (var i = 0; i < steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: AppConstants.primaryTextOf(context).withValues(alpha: 0.12), shape: BoxShape.circle),
                  child: Icon(steps[i].$1, color: AppConstants.primaryTextOf(context), size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${i + 1}. ${steps[i].$2}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                      const SizedBox(height: 2),
                      Text(steps[i].$3, style: TextStyle(fontSize: 13, height: 1.4, color: Theme.of(context).hintColor)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppConstants.warningColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.lightbulb_outline_rounded, size: 18, color: AppConstants.warningColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  t.translate(
                    'ถ้าไม่มาภายในเวลา คิวจะถูกส่งต่อให้คนถัดไปอัตโนมัติ · ผ้าค้างในเครื่องไม่ล็อคการใช้งาน ระบบแค่แจ้งเตือนเจ้าของผ้า',
                    "If you don't show up in time, your spot passes on automatically. Leftover laundry never locks the machine; the owner is just notified.",
                  ),
                  style: const TextStyle(fontSize: 12.5, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(onPressed: () => Navigator.pop(context), child: Text(t.translate('เข้าใจแล้ว', 'Got it'))),
        ),
      ],
    );
  }
}

/// กรอบ bottom sheet มาตรฐาน (หัวจับ + มุมโค้ง + เลื่อนได้)
class _SheetFrame extends StatelessWidget {
  final List<Widget> children;
  const _SheetFrame({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(22, 12, 22, 16 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 18),
              decoration: BoxDecoration(color: AppConstants.borderOf(context), borderRadius: BorderRadius.circular(2)),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}
