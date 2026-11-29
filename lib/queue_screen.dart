import 'dart:async';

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
import 'usage_limit.dart';
import 'wash_screen.dart';

/// จองคิว / เช็คคิว ของเครื่องซักผ้าแต่ละเครื่อง
/// Firestore: WASHER/{id}/QUEUE/{doc}  (ดูกติกาใน Firebase_Structure)
///
/// โครงหน้าจอ (บนลงล่าง)
///   1. การ์ดสถานะหลัก — บอกว่า "ตอนนี้คุณอยู่ตรงไหน / ต้องทำอะไร" ในประโยคเดียว
///   2. ขั้นตอน 4 ขั้น — จองคิว → รอคิว → ถึงคิว → เริ่มซัก
///   3. ลำดับคิว — ช่อง 1–5 เห็นทันทีว่ามีกี่คน คุณอยู่ตรงไหน
///   4. สถานะผ้าในเครื่อง (load cell)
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
enum _Mode {
  unavailable, // ปิดปรับปรุง / ออฟไลน์
  free, // เครื่องว่าง ไม่มีคิว
  canJoin, // จองคิวต่อท้ายได้
  full, // คิวเต็ม
  waiting, // อยู่ในคิว ยังไม่ใช่คิวแรก
  next, // คิวแรก แต่เครื่องยังซักอยู่
  myTurn, // ถึงคิว (ยังไม่เริ่มนับเวลา เช่น ผ้าคนก่อนยังอยู่)
  myTurnTimed, // ถึงคิว + กำลังนับ 10 นาที
  resting, // ☕ เครื่องพัก (ใช้ต่อเนื่องครบกำหนด) — คิวแรกยังเริ่มไม่ได้
}

/// สีของสถานะ "พักเครื่อง"
const Color _restColor = Color(0xFF8D6E63);

/// แถบสลับเครื่อง — แสดงเมื่อผู้ใช้มีคิวมากกว่า 1 เครื่อง (USER.Active_queues)
class _QueueSwitcher extends StatefulWidget {
  final String currentWasherId;
  final String? uid;
  final AppProvider t;
  const _QueueSwitcher({required this.currentWasherId, required this.uid, required this.t});

  @override
  State<_QueueSwitcher> createState() => _QueueSwitcherState();
}

class _QueueSwitcherState extends State<_QueueSwitcher> {
  late final Stream<List<MyQueueRef>>? _refs =
      widget.uid == null ? null : DormBookingService.watchMyQueues(widget.uid!);
  final Map<String, Map<String, dynamic>> _washers = {}; // cache ข้อมูลเครื่อง
  final Set<String> _loading = {};

  void _load(Iterable<String> ids) {
    final missing = ids.where((id) => !_washers.containsKey(id) && !_loading.contains(id)).toList();
    if (missing.isEmpty) return;
    _loading.addAll(missing);
    for (final id in missing) {
      FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(id).get().then((d) {
        if (!mounted) return;
        setState(() {
          _washers[id] = d.data() ?? const {};
          _loading.remove(id);
        });
      }).catchError((_) {
        _loading.remove(id);
      });
    }
  }

  void _open(MyQueueRef r) {
    final w = _washers[r.washerId] ?? const {};
    final duration = AppConstants.washDurationSeconds(w['Washer_duration']);
    Navigator.pushReplacement(
      context,
      smoothRoute(QueueScreen(
        washerId: r.washerId,
        washerName: (w['Washer_name'] as String?) ?? 'เครื่องซักผ้า',
        dormitoryId: r.dormId,
        location: (w['Washer_location'] as String?) ?? '',
        price: int.tryParse(w['Washer_price']?.toString() ?? '') ?? 0,
        durationMinutes: (duration / 60).ceil(),
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stream = _refs;
    if (stream == null) return const SizedBox.shrink();
    return StreamBuilder<List<MyQueueRef>>(
      stream: stream,
      builder: (context, snap) {
        final refs = snap.data ?? const <MyQueueRef>[];
        if (refs.length < 2 || !refs.any((r) => r.washerId == widget.currentWasherId)) return const SizedBox.shrink();
        _load(refs.map((r) => r.washerId));
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final r in refs)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: const Icon(Icons.local_laundry_service_rounded, size: 16),
                      label: Text((_washers[r.washerId]?['Washer_name'] as String?) ?? widget.t.translate('เครื่อง...', 'Machine...')),
                      selected: r.washerId == widget.currentWasherId,
                      onSelected: (sel) {
                        if (r.washerId != widget.currentWasherId && _washers.containsKey(r.washerId)) _open(r);
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _QueueScreenState extends State<QueueScreen> {
  bool _isJoining = false;
  bool _isLeaving = false;
  final Map<String, Future<String>> _names = {};

  // สร้าง stream ครั้งเดียว ไม่ให้ subscribe ใหม่ทุกครั้งที่ rebuild
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _washerStream =
      QueueService.washerRef(widget.washerId).snapshots();
  late final Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _queueStream =
      QueueService.watchQueue(widget.washerId).asBroadcastStream();
  late final Stream<LiveSensorData> _sensorStream = SensorService.watch(widget.washerId).asBroadcastStream();

  String get _turnTh => AppConstants.durationLabel(AppConstants.queueTurn);
  String get _turnEn => AppConstants.durationLabel(AppConstants.queueTurn, thai: false);

  Future<String> _userName(String uid) {
    return _names.putIfAbsent(uid, () async {
      try {
        final doc = await FirebaseFirestore.instance.collection(AppConstants.colUser).doc(uid).get();
        final name = doc.data()?['User_name'] as String?;
        if (name != null && name.trim().isNotEmpty) return name.trim();
      } catch (_) {}
      return 'ผู้ใช้';
    });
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
      appBar: AppBar(
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(t.translate('คิว · ${widget.washerName}', 'Queue · ${widget.washerName}')),
            Text(
              widget.location,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: Theme.of(context).hintColor),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: t.translate('คิวทำงานยังไง', 'How it works'),
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: () => _showHowItWorks(t),
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _washerStream,
        builder: (context, washerSnap) {
          final w = washerSnap.data?.data() ?? {};
          final status = AppConstants.washerStatusOf(w['Washer_status']);
          final finishTime = (w['Washer_finish_time'] as Timestamp?)?.toDate();
          // เลยเวลาซักเสร็จแล้วแต่สถานะยังค้าง busy (รอ ESP32/แอปปิดรอบ) → ถือว่าว่าง
          final isBusy = status == AppConstants.washerBusy && (finishTime == null || finishTime.isAfter(DateTime.now()));
          final isMaintenance = status == AppConstants.washerMaintenance;
          final clothesDetected = w['Clothes_detected'] == true;
          final lastSeen = w['Washer_last_seen'] as Timestamp?;
          final isOffline = status == AppConstants.washerOffline ||
              (lastSeen != null &&
                  DateTime.now().difference(lastSeen.toDate()).inMinutes >= AppConstants.offlineThresholdMinutes);

          return StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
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
              final myExpiresAt = (myData?['Queue_expires_at'] as Timestamp?)?.toDate();
              final myActive =
                  AppConstants.queueStatusOf(myData?['Queue_status']) == AppConstants.queueActive && myExpiresAt != null;
              final isFull = docs.length >= AppConstants.maxQueuePerWasher;

              // ☕ พักเครื่อง + เวลาที่แต่ละคิวจะได้ซัก (รวมช่วงพักแล้ว) — lib/usage_limit.dart
              final now = DateTime.now();
              final restUntil = (!isBusy && !isMaintenance && !isOffline) ? UsageLimit.restingUntil(w, now) : null;
              final slots = UsageLimit.project(w, docs.length + 1, now);
              final myIdx = myEntry != null ? myIndex : docs.length; // คิวของฉัน / คิวถ้าจองตอนนี้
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

              // เวลารอโดยประมาณ (นาที) = รอบปัจจุบัน + รอบของคนข้างหน้า + ช่วงพักเครื่อง
              final eta = mySlot.minutesFrom(now);

              return Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      physics: const BouncingScrollPhysics(),
                      children: [
                        // สลับเครื่อง (มีคิวหลายเครื่อง)
                        _QueueSwitcher(currentWasherId: widget.washerId, uid: uid, t: t),
                        _buildHero(
                          t,
                          mode,
                          position: myPosition,
                          queueLength: docs.length,
                          eta: eta,
                          finishTime: isBusy ? finishTime : null,
                          expiresAt: myExpiresAt,
                          clothesDetected: clothesDetected,
                          isMaintenance: isMaintenance,
                          etaAt: mySlot.start,
                          restAhead: restAhead,
                          restUntil: restUntil,
                          hasEntry: myEntry != null,
                        ),
                        if (mode != _Mode.unavailable && mode != _Mode.free && (mode != _Mode.resting || myEntry != null)) ...[
                          const SizedBox(height: 18),
                          _StepTracker(step: _stepOf(mode), t: t),
                        ],
                        const SizedBox(height: 24),
                        _sectionTitle(
                          t.translate('ลำดับคิว', 'Queue'),
                          trailing: '${docs.length}/${AppConstants.maxQueuePerWasher}',
                        ),
                        const SizedBox(height: 10),
                        _QueueStrip(
                          docs: docs,
                          myUid: uid,
                          isBusy: isBusy,
                          finishTime: isBusy ? finishTime : null,
                          restUntil: restUntil,
                          slots: slots,
                          nameOf: _userName,
                          t: t,
                        ),
                        const SizedBox(height: 24),
                        _sectionTitle(t.translate('ผ้าในเครื่อง', 'Laundry in drum')),
                        const SizedBox(height: 10),
                        _LiveClothesCard(
                          stream: _sensorStream,
                          isBusy: isBusy,
                          clothesDetected: clothesDetected,
                          appProvider: t,
                          onTap: _openSensorScreen,
                        ),
                      ],
                    ),
                  ),
                  _buildBottomBar(t, mode,
                      myEntry: myEntry, myPosition: myPosition, queueLength: docs.length, restUntil: restUntil),
                ],
              );
            },
          );
        },
      ),
    );
  }

  int _stepOf(_Mode mode) {
    switch (mode) {
      case _Mode.waiting:
      case _Mode.next:
      case _Mode.resting:
        return 1;
      case _Mode.myTurn:
      case _Mode.myTurnTimed:
        return 2;
      default:
        return 0;
    }
  }

  Widget _sectionTitle(String text, {String? trailing}) {
    return Row(
      children: [
        Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        const Spacer(),
        if (trailing != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: AppConstants.primaryColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              trailing,
              style: const TextStyle(color: AppConstants.primaryColor, fontWeight: FontWeight.w600, fontSize: 12),
            ),
          ),
      ],
    );
  }

  // ------------------------------------------------------------
  // การ์ดสถานะหลัก
  // ------------------------------------------------------------
  Widget _buildHero(
    AppProvider t,
    _Mode mode, {
    required int position,
    required int queueLength,
    required int eta,
    required DateTime? finishTime,
    required DateTime? expiresAt,
    required bool clothesDetected,
    required bool isMaintenance,
    required DateTime etaAt,
    required bool restAhead,
    required DateTime? restUntil,
    required bool hasEntry,
  }) {
    final Color color;
    final IconData icon;
    final String title;
    final String subtitle;
    Widget? big; // ตัวเลข / วงนับถอยหลัง ด้านขวา
    String? note; // ข้อความเสริมด้านล่าง

    final endText = finishTime != null ? DateFormat('HH:mm').format(finishTime) : null;
    final etaText = DateFormat('HH:mm').format(etaAt);
    final maxTh = AppConstants.durationLabel(AppConstants.maxContinuous);
    final maxEn = AppConstants.durationLabel(AppConstants.maxContinuous, thai: false);
    final restTh = AppConstants.durationLabel(AppConstants.rest);
    final restEn = AppConstants.durationLabel(AppConstants.rest, thai: false);
    final restNote = t.translate('☕ รวมเวลาพักเครื่อง $restTh แล้ว (ใช้ต่อเนื่องได้ไม่เกิน $maxTh)',
        '☕ Includes a $restEn machine rest (max $maxEn continuous use)');

    switch (mode) {
      case _Mode.unavailable:
        color = isMaintenance ? AppConstants.errorColor : AppConstants.offlineColor;
        icon = isMaintenance ? Icons.build_circle_rounded : Icons.cloud_off_rounded;
        title = isMaintenance
            ? t.translate('เครื่องปิดปรับปรุง', 'Under maintenance')
            : t.translate('เครื่องขาดการเชื่อมต่อ', 'Machine offline');
        subtitle = t.translate('ตอนนี้ยังจองคิวเครื่องนี้ไม่ได้ ลองเครื่องอื่นในหอนี้', "You can't queue for this machine right now");
        break;
      case _Mode.free:
        color = AppConstants.successColor;
        icon = Icons.check_circle_rounded;
        title = t.translate('เครื่องว่าง พร้อมใช้งาน', 'Free to use');
        subtitle = t.translate('เริ่มซักได้ทันที หรือจองไว้ก่อนแล้วมาภายใน $_turnTh',
            'Start now, or reserve and come within $_turnEn');
        if (clothesDetected) {
          note = t.translate('ตอนนี้มีผ้าอยู่ในเครื่อง ไม่ล็อกเครื่อง เริ่มซักได้ตามปกติ', 'There is laundry in the machine. It is not locked — you can still start');
        }
        break;
      case _Mode.canJoin:
        color = AppConstants.primaryColor;
        icon = Icons.group_add_rounded;
        title = queueLength == 0
            ? t.translate('เครื่องกำลังซักอยู่', 'Machine in use')
            : t.translate('มี $queueLength คิวรออยู่', '$queueLength in queue');
        subtitle = t.translate('จองตอนนี้ ระบบจะเลือกเครื่องที่ได้ซักเร็วที่สุดในหอให้', 'Book now and we pick the soonest machine in this dorm');
        big = _BigValue(value: '~$eta', unit: t.translate('นาที', 'min'), color: color);
        note = restAhead
            ? t.translate('ถ้าจองเครื่องนี้ ซักได้ประมาณ $etaText น. · $restNote', 'Here you could wash ~$etaText · $restNote')
            : endText != null
                ? t.translate('รอบปัจจุบันเสร็จประมาณ $endText น.', 'Current cycle ends ~$endText')
                : null;
        break;
      case _Mode.full:
        color = AppConstants.warningColor;
        icon = Icons.do_not_disturb_on_outlined;
        title = t.translate('คิวเต็มแล้ว', 'Queue is full');
        subtitle = t.translate('เครื่องนี้รับได้สูงสุด ${AppConstants.maxQueuePerWasher} คิว กดจองเพื่อให้ระบบหาเครื่องอื่นในหอ',
            'Max ${AppConstants.maxQueuePerWasher} people here. Book to get another machine in this dorm');
        break;
      case _Mode.waiting:
        color = AppConstants.primaryColor;
        icon = Icons.hourglass_top_rounded;
        title = t.translate('คุณอยู่คิวที่ $position', "You're #$position");
        subtitle = t.translate('อีก ${position - 1} คิวก่อนถึงคุณ · ซักได้ประมาณ $etaText น.',
            '${position - 1} ahead of you · wash around $etaText');
        big = _BigValue(value: '#$position', color: color);
        note = restAhead
            ? restNote
            : t.translate('ไม่ต้องรอหน้าเครื่อง เราจะแจ้งเตือนเมื่อถึงคิว', "No need to wait here. We'll notify you");
        break;
      case _Mode.next:
        color = AppConstants.primaryColor;
        icon = Icons.near_me_rounded;
        title = t.translate('คุณเป็นคิวถัดไป!', "You're next!");
        subtitle = restAhead
            ? t.translate('ซักเสร็จแล้วเครื่องต้องพัก · ซักได้ประมาณ $etaText น.', 'The machine rests after this cycle · ~$etaText')
            : endText != null
                ? t.translate('เครื่องจะว่างประมาณ $endText น.', 'Machine frees up ~$endText')
                : t.translate('รอให้รอบปัจจุบันซักเสร็จ', 'Waiting for the current cycle');
        big = _BigValue(value: '#1', color: color);
        note = restAhead
            ? restNote
            : t.translate('เมื่อเครื่องว่าง คุณมีเวลา $_turnTh ในการเริ่มซัก', 'Once free, you have $_turnEn to start');
        break;
      case _Mode.resting:
        final ru = restUntil ?? DateTime.now();
        final ruText = DateFormat('HH:mm').format(ru);
        color = _restColor;
        icon = Icons.coffee_rounded;
        title = t.translate('เครื่องกำลังพัก', 'Machine is resting');
        subtitle = t.translate('ใช้งานต่อเนื่องครบ $maxTh แล้ว · ใช้ได้อีกครั้ง $ruText น.',
            'Used for $maxEn straight · available again at $ruText');
        big = _CountdownRing(
          expiresAt: ru,
          totalSeconds: AppConstants.rest.inSeconds,
          color: color,
          t: t,
          label: t.translate('พักอีก', 'rest'),
          urgentSeconds: 0,
          onDone: () { if (mounted) setState(() {}); },
        );
        note = hasEntry
            ? t.translate('คุณเป็นคิวแรก พักเสร็จเราจะแจ้งเตือน แล้วคุณมีเวลา $_turnTh ในการเริ่มซัก',
                "You're first. We'll notify you when it's ready, then you have $_turnEn to start")
            : t.translate('จองไว้ก่อนได้ พักเสร็จระบบจะเรียกคิวแรกให้มาเริ่มซัก',
                'You can book now. The first in line is called when the rest ends');
        break;
      case _Mode.myTurn:
        color = AppConstants.successColor;
        icon = Icons.celebration_rounded;
        title = t.translate('ถึงคิวของคุณแล้ว!', "It's your turn!");
        subtitle = t.translate('ไปที่เครื่องแล้วกด "เริ่มซักผ้า" ได้เลย', 'Go to the machine and tap "Start washing"');
        if (clothesDetected) {
          note = t.translate('ตอนนี้มีผ้าอยู่ในเครื่อง ไม่ล็อกเครื่อง เริ่มซักได้ตามปกติ', 'There is laundry in the machine. It is not locked — you can still start');
        }
        break;
      case _Mode.myTurnTimed:
        color = AppConstants.successColor;
        icon = Icons.celebration_rounded;
        title = t.translate('ถึงคิวของคุณแล้ว!', "It's your turn!");
        subtitle = t.translate('กรุณาเริ่มซักก่อนหมดเวลา ไม่อย่างนั้นคิวจะถูกส่งต่อ', 'Start before the timer ends or your spot passes on');
        big = _CountdownRing(expiresAt: expiresAt!, totalSeconds: AppConstants.queueTurn.inSeconds, color: color, t: t);
        if (clothesDetected) {
          note = t.translate('ตอนนี้มีผ้าอยู่ในเครื่อง ไม่ล็อกเครื่อง เริ่มซักได้ตามปกติ', 'There is laundry in the machine. It is not locked — you can still start');
        }
        break;
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          colors: [color.withValues(alpha: 0.16), color.withValues(alpha: 0.05)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
                      child: Icon(icon, color: Colors.white, size: 22),
                    ),
                    const SizedBox(height: 12),
                    Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: color, height: 1.25)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: const TextStyle(fontSize: 13.5, height: 1.4)),
                  ],
                ),
              ),
              if (big != null) ...[const SizedBox(width: 12), big],
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 16, color: Theme.of(context).hintColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(note, style: TextStyle(fontSize: 12.5, height: 1.35, color: Theme.of(context).hintColor)),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    )
        .animate(key: ValueKey(mode))
        .fadeIn(duration: 300.ms)
        .scale(begin: const Offset(0.98, 0.98), duration: 300.ms, curve: Curves.easeOutCubic);
  }

  // ------------------------------------------------------------
  // ปุ่มด้านล่าง: แสดงเฉพาะสิ่งที่ทำได้ในสถานะนั้น
  // ------------------------------------------------------------
  Widget _buildBottomBar(
    AppProvider t,
    _Mode mode, {
    required QueryDocumentSnapshot<Map<String, dynamic>>? myEntry,
    required int myPosition,
    required int queueLength,
    DateTime? restUntil,
  }) {
    Widget? primary;
    Widget? secondary;

    const busyIndicator = SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
    );

    switch (mode) {
      case _Mode.free:
        primary = ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: AppConstants.successColor),
          onPressed: _openWashScreen,
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(t.translate('เริ่มซักผ้าเลย', 'Start washing')),
        );
        secondary = OutlinedButton.icon(
          onPressed: _isJoining ? null : _openBooking,
          icon: const Icon(Icons.event_available_rounded, size: 20),
          label: Text(t.translate('จองไว้ก่อน (มาภายใน $_turnTh)', 'Reserve ($_turnEn)')),
        );
        break;
      case _Mode.canJoin:
        primary = ElevatedButton.icon(
          onPressed: _isJoining ? null : _openBooking,
          icon: _isJoining ? busyIndicator : const Icon(Icons.group_add_rounded),
          label: Text(t.translate('จองคิวซักผ้า', 'Book a washer')),
        );
        break;
      case _Mode.full:
      case _Mode.unavailable:
        primary = ElevatedButton(
          onPressed: null,
          child: Text(mode == _Mode.full ? t.translate('คิวเต็มแล้ว', 'Queue full') : t.translate('ยังจองไม่ได้', 'Unavailable')),
        );
        break;
      case _Mode.myTurn:
      case _Mode.myTurnTimed:
        primary = ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: AppConstants.successColor),
          // คิวจะถูกลบออกเองตอนชำระเงินสำเร็จใน WashScreen
          onPressed: _openWashScreen,
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(t.translate('เริ่มซักผ้า', 'Start washing')),
        );
        break;
      case _Mode.resting:
        if (myEntry == null) {
          final at = restUntil != null ? DateFormat('HH:mm').format(restUntil) : '';
          primary = ElevatedButton.icon(
            onPressed: _isJoining ? null : _openBooking,
            icon: _isJoining ? busyIndicator : const Icon(Icons.group_add_rounded),
            label: Text(t.translate('จองคิว (ซักได้ $at น.)', 'Book (from $at)')),
          );
        }
        break;
      case _Mode.waiting:
      case _Mode.next:
        break;
    }

    if (myEntry != null) {
      secondary = TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: AppConstants.errorColor),
        onPressed: _isLeaving ? null : () => _confirmLeave(t, myEntry.id, myPosition),
        icon: const Icon(Icons.logout_rounded, size: 18),
        label: Text(t.translate('ยกเลิกคิว', 'Leave queue')),
      );
    }

    if (primary == null && secondary == null) return const SizedBox.shrink();

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.of(context).padding.bottom + 12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: Border(top: BorderSide(color: AppConstants.borderOf(context))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (primary != null) SizedBox(width: double.infinity, height: 50, child: primary),
          if (primary != null && secondary != null) const SizedBox(height: 8),
          if (secondary != null) SizedBox(width: double.infinity, height: primary != null ? 46 : 50, child: secondary),
        ],
      ),
    );
  }
}

// ============================================================
// ตัวเลขใหญ่ด้านขวาของการ์ดสถานะ
// ============================================================
class _BigValue extends StatelessWidget {
  final String value;
  final String? unit;
  final Color color;
  const _BigValue({required this.value, this.unit, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 84,
      height: 84,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Theme.of(context).cardColor,
        border: Border.all(color: color.withValues(alpha: 0.35), width: 3),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(value, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: color, height: 1.1)),
            ),
          ),
          if (unit != null) Text(unit!, style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
        ],
      ),
    );
  }
}

/// วงนับถอยหลังเมื่อถึงคิว (เปลี่ยนเป็นสีแดงเมื่อเหลือไม่ถึง 2 นาที)
class _CountdownRing extends StatefulWidget {
  final DateTime expiresAt;
  final int totalSeconds;
  final Color color;
  final AppProvider t;
  final String? label; // ข้อความใต้ตัวเลข (ค่าเริ่มต้น "เหลือเวลา")
  final int urgentSeconds; // เหลือน้อยกว่านี้ → สีแดง (0 = ไม่เปลี่ยนสี)
  final VoidCallback? onDone; // ครบเวลาแล้ว (เรียกครั้งเดียว)
  const _CountdownRing({
    required this.expiresAt,
    required this.totalSeconds,
    required this.color,
    required this.t,
    this.label,
    this.urgentSeconds = 120,
    this.onDone,
  });

  @override
  State<_CountdownRing> createState() => _CountdownRingState();
}

class _CountdownRingState extends State<_CountdownRing> {
  Timer? _timer;
  bool _doneCalled = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (!_doneCalled && !widget.expiresAt.isAfter(DateTime.now())) {
        _doneCalled = true;
        widget.onDone?.call();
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
    var left = widget.expiresAt.difference(DateTime.now()).inSeconds;
    if (left < 0) left = 0;
    final progress = (left / widget.totalSeconds).clamp(0.0, 1.0);
    final c = left <= widget.urgentSeconds ? AppConstants.errorColor : widget.color;
    final text = '${(left ~/ 60).toString().padLeft(2, '0')}:${(left % 60).toString().padLeft(2, '0')}';

    return SizedBox(
      width: 92,
      height: 92,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 7,
              strokeCap: StrokeCap.round,
              color: c,
              backgroundColor: c.withValues(alpha: 0.15),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: c,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(widget.label ?? widget.t.translate('เหลือเวลา', 'left'),
                  style: TextStyle(fontSize: 10.5, color: Theme.of(context).hintColor)),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================
// ขั้นตอน 4 ขั้น: จองคิว → รอคิว → ถึงคิว → เริ่มซัก
// ============================================================
class _StepTracker extends StatelessWidget {
  final int step; // 0 = ยังไม่จอง, 1 = รอคิว, 2 = ถึงคิว
  final AppProvider t;
  const _StepTracker({required this.step, required this.t});

  @override
  Widget build(BuildContext context) {
    final labels = [
      t.translate('จองคิว', 'Join'),
      t.translate('รอคิว', 'Wait'),
      t.translate('ถึงคิว', 'Your turn'),
      t.translate('เริ่มซัก', 'Wash'),
    ];
    const icons = [
      Icons.group_add_rounded,
      Icons.hourglass_top_rounded,
      Icons.notifications_active_rounded,
      Icons.local_laundry_service_rounded,
    ];
    final inactive = Theme.of(context).dividerColor;
    final hint = Theme.of(context).hintColor;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < 4; i++) ...[
          Expanded(
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < step
                        ? AppConstants.primaryColor
                        : i == step
                            ? AppConstants.primaryColor.withValues(alpha: 0.15)
                            : Colors.transparent,
                    border: Border.all(
                      color: i <= step ? AppConstants.primaryColor : inactive,
                      width: i == step ? 2 : 1.2,
                    ),
                  ),
                  child: Icon(
                    i < step ? Icons.check_rounded : icons[i],
                    size: 17,
                    color: i < step ? Colors.white : (i == step ? AppConstants.primaryColor : hint.withValues(alpha: 0.6)),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  labels[i],
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: i == step ? FontWeight.w600 : FontWeight.w400,
                    color: i <= step ? AppConstants.primaryColor : hint,
                  ),
                ),
              ],
            ),
          ),
          if (i < 3)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Container(width: 14, height: 2, color: i < step ? AppConstants.primaryColor : inactive),
            ),
        ],
      ],
    );
  }
}

// ============================================================
// ลำดับคิวแบบช่อง: [เครื่อง] 1 2 3 4 5
// ============================================================
class _QueueStrip extends StatelessWidget {
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
  final String? myUid;
  final bool isBusy;
  final DateTime? finishTime;
  final DateTime? restUntil; // ☕ เครื่องกำลังพักถึงเมื่อไร
  final List<QueueSlotEstimate> slots; // เวลาที่แต่ละคิวจะได้ซัก
  final Future<String> Function(String uid) nameOf;
  final AppProvider t;

  const _QueueStrip({
    required this.docs,
    required this.myUid,
    required this.isBusy,
    required this.finishTime,
    required this.restUntil,
    required this.slots,
    required this.nameOf,
    required this.t,
  });

  @override
  Widget build(BuildContext context) {
    final resting = !isBusy && restUntil != null;
    final machineColor = isBusy ? AppConstants.warningColor : (resting ? _restColor : AppConstants.successColor);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(color: AppConstants.borderOf(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // เครื่อง (สถานะปัจจุบัน)
          Expanded(
            child: _slot(
              context,
              circle: Container(
                decoration: BoxDecoration(color: machineColor.withValues(alpha: 0.15), shape: BoxShape.circle),
                child: Icon(resting ? Icons.coffee_rounded : Icons.local_laundry_service_rounded, color: machineColor, size: 22),
              ),
              label: isBusy
                  ? t.translate('กำลังซัก', 'In use')
                  : (resting ? t.translate('พัก', 'Resting') : t.translate('ว่าง', 'Free')),
              labelColor: machineColor,
              sub: isBusy && finishTime != null
                  ? DateFormat('HH:mm').format(finishTime!)
                  : (resting ? DateFormat('HH:mm').format(restUntil!) : null),
            ),
          ),
          for (var i = 0; i < AppConstants.maxQueuePerWasher; i++)
            Expanded(child: i < docs.length ? _filledSlot(context, i) : _emptySlot(context, i)),
        ],
      ),
    );
  }

  Widget _filledSlot(BuildContext context, int i) {
    final data = docs[i].data();
    final uid = data['Queue_User_ID']?.toString() ?? '';
    final isMe = uid == myUid;
    final active = AppConstants.queueStatusOf(data['Queue_status']) == AppConstants.queueActive;
    final color = active ? AppConstants.successColor : AppConstants.primaryColor;

    return _slot(
      context,
      circle: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isMe ? color : color.withValues(alpha: 0.12),
          border: isMe ? Border.all(color: color.withValues(alpha: 0.35), width: 3) : null,
        ),
        child: Text(
          '${i + 1}',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: isMe ? Colors.white : color),
        ),
      ),
      labelWidget: isMe
          ? Text(t.translate('คุณ', 'You'), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color))
          : FutureBuilder<String>(
              future: nameOf(uid),
              builder: (context, snap) => Text(
                snap.data ?? '...',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5),
              ),
            ),
      sub: active
          ? t.translate('ถึงคิว', 'Now')
          : (i < slots.length ? '${slots[i].restBefore ? '☕' : ''}${DateFormat('HH:mm').format(slots[i].start)}' : null),
      subColor: active ? AppConstants.successColor : (i < slots.length && slots[i].restBefore ? _restColor : null),
    );
  }

  Widget _emptySlot(BuildContext context, int i) {
    return _slot(
      context,
      circle: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Theme.of(context).dividerColor, width: 1.5),
        ),
        child: Text('${i + 1}', style: TextStyle(fontSize: 14, color: Theme.of(context).hintColor.withValues(alpha: 0.5))),
      ),
      label: t.translate('ว่าง', 'Open'),
      labelColor: Theme.of(context).hintColor.withValues(alpha: 0.6),
    );
  }

  Widget _slot(
    BuildContext context, {
    required Widget circle,
    String? label,
    Widget? labelWidget,
    Color? labelColor,
    String? sub,
    Color? subColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        children: [
          SizedBox(width: 40, height: 40, child: circle),
          const SizedBox(height: 6),
          labelWidget ??
              Text(
                label ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: labelColor ?? Theme.of(context).hintColor),
              ),
          if (sub != null)
            Text(
              sub,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: subColor ?? Theme.of(context).hintColor),
            ),
        ],
      ),
    );
  }
}

/// สถานะผ้าในเครื่องแบบเรียลไทม์จาก Load cell (RTDB)
class _LiveClothesCard extends StatelessWidget {
  final Stream<LiveSensorData> stream;
  final bool isBusy;
  final bool clothesDetected;
  final AppProvider appProvider;
  final VoidCallback onTap;

  const _LiveClothesCard({
    required this.stream,
    required this.isBusy,
    required this.clothesDetected,
    required this.appProvider,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = appProvider;
    return StreamBuilder<LiveSensorData>(
      stream: stream,
      builder: (context, snap) {
        final data = snap.data ?? LiveSensorData.empty;
        final live = !data.isStale;
        final hasClothes = live ? data.hasClothes : clothesDetected;

        final Color color;
        final IconData icon;
        final String title;
        final String subtitle;
        if (isBusy) {
          color = AppConstants.primaryColor;
          icon = Icons.local_laundry_service_outlined;
          title = t.translate('กำลังซักอยู่', 'Washing');
          subtitle = t.translate('ระบบจะตรวจผ้าค้างให้อัตโนมัติเมื่อซักเสร็จ', 'Checked automatically when the cycle ends');
        } else if (hasClothes) {
          color = AppConstants.warningColor;
          icon = Icons.checkroom_rounded;
          title = t.translate('ตอนนี้มีผ้าอยู่ในเครื่อง', 'Laundry inside now');
          subtitle = t.translate('ไม่ล็อกเครื่อง เริ่มซักตามคิวได้ตามปกติ', 'Not locked. You can still start');
        } else if (!data.hasData) {
          color = AppConstants.offlineColor;
          icon = Icons.sensors_off_rounded;
          title = t.translate('ยังไม่มีข้อมูลเซนเซอร์', 'No sensor data');
          subtitle = t.translate('เซนเซอร์ยังไม่ได้ส่งข้อมูล', 'The sensor has not reported yet');
        } else if (!data.hasLoadCell) {
          color = AppConstants.offlineColor;
          icon = Icons.scale_outlined;
          title = t.translate('ยังไม่ได้ติดตั้งเซนเซอร์น้ำหนัก', 'Weight sensor not installed');
          subtitle = t.translate('ตรวจผ้าค้างไม่ได้ กดเพื่อดูค่าไฟและน้ำ', 'Tap to see current and water flow');
        } else {
          color = AppConstants.successColor;
          icon = Icons.check_circle_outline_rounded;
          title = t.translate('ไม่มีผ้าในเครื่อง', 'Drum is empty');
          subtitle = t.translate('พร้อมให้คนถัดไปใช้งาน', 'Ready for the next person');
        }

        final weight = live && data.weightKg != null ? AppConstants.weightLabel(data.weightKg!, thai: false) : null;

        return Material(
          color: Theme.of(context).cardColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppConstants.cardRadius),
            side: BorderSide(color: AppConstants.borderOf(context)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                    child: Icon(icon, color: color, size: 21),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                        const SizedBox(height: 2),
                        Text(subtitle, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12, height: 1.3)),
                      ],
                    ),
                  ),
                  if (weight != null) ...[
                    const SizedBox(width: 8),
                    Text(weight, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13)),
                  ],
                  Icon(Icons.chevron_right_rounded, color: Theme.of(context).hintColor),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ============================================================
// Bottom sheet ยืนยันการจอง
// ============================================================
/// Bottom sheet "คิวทำงานยังไง"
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
                  decoration: BoxDecoration(color: AppConstants.primaryColor.withValues(alpha: 0.12), shape: BoxShape.circle),
                  child: Icon(steps[i].$1, color: AppConstants.primaryColor, size: 18),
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
