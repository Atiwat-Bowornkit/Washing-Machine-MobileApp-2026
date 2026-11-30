import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'animations.dart';
import 'app_buttons.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'constants.dart';
import 'dorm_booking_service.dart';
import 'dorm_booking_ui.dart';
import 'dorm_location.dart';
import 'dormitory_detail_screen.dart';
import 'laundry_sensor_screen.dart';
import 'queue_service.dart';
import 'queue_view_state.dart';
import 'sensor_service.dart';
import 'step_stack.dart';
import 'ui_tokens.dart';
import 'wash_screen.dart';

/// คิวของเครื่องซักผ้า 1 เครื่อง — ดีไซน์แบบ 4 "การ์ดซ้อนตามขั้นตอน"
/// แผน: Docs/Queue/Queue_UI_Plan_Stepper.md · Firestore: WASHER/{id}/QUEUE/{uid}
///
/// QueueScreen  = ต่อ Firebase (stream เครื่อง/คิว/เซนเซอร์, ตัวอย่างการจอง, การกดปุ่ม)
/// QueueView    = แสดงผลอย่างเดียวจาก QueueViewState (ใช้ซ้ำในหน้า gallery: lib/dev/queue_gallery_main.dart)
///
/// สำรับ: ขั้นที่ 1 จองคิว → 2 รอคิว → 3 ถึงคิว → 4 ซัก (WashScreen)
/// การ์ดหน้า 4 บทบาท: preview (ขาว) · committed (กรมท่า) · action (กรมท่า + วงเหลือง) · paused (ขอบประ)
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

class _QueueScreenState extends State<QueueScreen> {
  bool _isJoining = false;
  bool _isLeaving = false;

  // stream สร้างใหม่ได้เมื่อกด "ลองใหม่"
  late Stream<DocumentSnapshot<Map<String, dynamic>>> _washerStream;
  late Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _queueStream;
  late final Stream<LiveSensorData> _sensorStream = SensorService.watch(widget.washerId).asBroadcastStream();
  late final Future<double?> _capacity = _loadCapacity();

  // ตัวอย่างการจองจริง (D3) — DormBookingService.preview() ใช้ตัวเลือกเครื่องเดียวกับตอนจอง
  BookingPlan? _plan;
  String? _planSig;
  Timer? _planDebounce;
  Timer? _planTimer;

  String get _turnTh => AppConstants.durationLabel(AppConstants.queueTurn);
  String get _turnEn => AppConstants.durationLabel(AppConstants.queueTurn, thai: false);

  @override
  void initState() {
    super.initState();
    _subscribe();
    _planTimer = Timer.periodic(const Duration(minutes: 1), (_) => _loadPlan());
  }

  @override
  void dispose() {
    _planDebounce?.cancel();
    _planTimer?.cancel();
    super.dispose();
  }

  void _subscribe() {
    _washerStream = QueueService.washerRef(widget.washerId).snapshots();
    _queueStream = QueueService.watchQueue(widget.washerId).asBroadcastStream();
  }

  void _retry() => setState(_subscribe);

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

  /// เรียก preview ใหม่เมื่อข้อมูลเครื่อง/คิวเปลี่ยน (หน่วง 0.8 วิ กันยิงถี่) — เฉพาะตอนยังไม่ได้จอง
  void _watchPlan(QueueViewState v) {
    if (v.booked) {
      _planSig = null;
      return;
    }
    final sig = '${v.mode}|${v.queueLength}|${v.isBusy}|${v.finishTime}|${v.restUntil}';
    if (sig == _planSig) return;
    _planSig = sig;
    _planDebounce?.cancel();
    _planDebounce = Timer(const Duration(milliseconds: 800), _loadPlan);
  }

  Future<void> _loadPlan() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || _planSig == null) return;
    try {
      final plan = await DormBookingService.preview(widget.dormitoryId, uid, 1);
      if (mounted) setState(() => _plan = plan);
    } catch (e) {
      debugPrint('Booking preview error: $e');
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
    final ok = await showLeaveQueueDialog(context, t, position);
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

  void _openWashScreen([QueueViewState? v]) {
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
        bookedAt: v?.myCreated,
        turnAt: v?.isTurn == true ? (v?.myTurnStarted ?? DateTime.now()) : null,
      )),
    );
  }

  void _openSensorScreen() {
    Navigator.push(
      context,
      smoothRoute(LaundrySensorScreen(washerId: widget.washerId, washerName: widget.washerName, location: widget.location)),
    );
  }

  /// เครื่องนี้ใช้ไม่ได้ → ไปหน้าหอ (เลือกเครื่องอื่น)
  Future<void> _openOtherMachines() async {
    try {
      final d = await FirebaseFirestore.instance.collection(AppConstants.colDormitory).doc(widget.dormitoryId).get();
      final data = d.data() ?? const <String, dynamic>{};
      final loc = DormLocation.fromDoc(data);
      if (!mounted) return;
      Navigator.push(
        context,
        smoothRoute(DormitoryDetailScreen(
          dormName: (data['Dormitory_name'] as String?) ?? '',
          dormId: widget.dormitoryId,
          lat: loc.lat,
          lng: loc.lng,
          imageUrl: (data['Dormitory_image_url'] as String?) ?? '',
        )),
      );
    } catch (e) {
      debugPrint('Open dorm error: $e');
    }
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

    Widget view(QueueViewState? v, {bool error = false}) => QueueView(
          t: t,
          state: v,
          error: error,
          washerId: widget.washerId,
          washerName: widget.washerName,
          price: widget.price,
          durationMinutes: widget.durationMinutes,
          plan: v != null && !v.booked ? _plan : null,
          sensor: _sensorStream,
          capacity: _capacity,
          joining: _isJoining,
          leaving: _isLeaving,
          onBook: _openBooking,
          onStartWash: () => _openWashScreen(v),
          onLeave: (v != null && v.myDocId != null) ? () => _confirmLeave(t, v.myDocId!, v.position) : null,
          onRetry: _retry,
          onOtherMachines: _openOtherMachines,
          onSensor: _openSensorScreen,
          onTimePassed: () {
            if (mounted) setState(() {});
          },
        );

    return Scaffold(
      backgroundColor: context.sak.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _TopBar(
              washerId: widget.washerId,
              washerName: widget.washerName,
              uid: uid,
              t: t,
              onHelp: () => _showHowItWorks(t),
            ),
            Expanded(
              child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: _washerStream,
                builder: (context, washerSnap) => StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
                  stream: _queueStream,
                  builder: (context, queueSnap) {
                    if (queueSnap.hasError || washerSnap.hasError) return view(null, error: true);
                    if (!queueSnap.hasData || !washerSnap.hasData) return view(null);
                    final v = QueueViewState.compute(
                      washer: washerSnap.data!.data() ?? const {},
                      queue: [for (final d in queueSnap.data!) QueueEntry(d.id, d.data())],
                      uid: uid,
                      now: DateTime.now(),
                    );
                    _watchPlan(v);
                    return view(v);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// dialog ยืนยันยกเลิกคิว — ปุ่มปลอดภัย ("อยู่ในคิวต่อ") เป็นปุ่มเด่น
Future<bool?> showLeaveQueueDialog(BuildContext context, AppProvider t, int position) {
  return showDialog<bool>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) {
      final tk = ctx.sak;
      return Dialog(
        backgroundColor: tk.surface,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.card)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(t.translate('ยกเลิกคิว?', 'Leave the queue?'), style: AppText.h2.copyWith(color: tk.ink)),
                ),
                const SizedBox(height: AppSpace.sm),
                Text(
                  t.translate(
                    'คุณจะเสียคิวที่ $position และต้องจองใหม่ถ้าต้องการใช้เครื่องนี้',
                    "You'll lose spot #$position and need to join again to use this machine.",
                  ),
                  style: AppText.body.copyWith(color: tk.text2),
                ),
                const SizedBox(height: AppSpace.xl),
                PrimaryButton(label: t.translate('อยู่ในคิวต่อ', 'Stay in queue'), onPressed: () => Navigator.pop(ctx, false)),
                const SizedBox(height: AppSpace.sm),
                DangerButton(label: t.translate('ยกเลิกคิว', 'Leave queue'), onPressed: () => Navigator.pop(ctx, true)),
              ],
            ),
          ),
        ),
      );
    },
  );
}

// ============================================================
// QueueView — แสดงผลอย่างเดียว (ไม่อ่าน Firebase)
// ============================================================
class QueueView extends StatelessWidget {
  final AppProvider t;
  final QueueViewState? state; // null = กำลังโหลด
  final bool error;
  final String washerId;
  final String washerName;
  final int price;
  final int durationMinutes;
  final BookingPlan? plan; // ตัวอย่างการจองจริง (เฉพาะตอนยังไม่จอง)
  final Stream<LiveSensorData> sensor;
  final Future<double?> capacity;
  final bool joining;
  final bool leaving;
  final VoidCallback onBook;
  final VoidCallback onStartWash;
  final VoidCallback? onLeave;
  final VoidCallback onRetry;
  final VoidCallback onOtherMachines;
  final VoidCallback onSensor;
  final VoidCallback onTimePassed; // ถึงเวลาที่สถานะควรเปลี่ยนเอง (พักเสร็จ / หมดเวลา)

  const QueueView({
    super.key,
    required this.t,
    required this.state,
    this.error = false,
    required this.washerId,
    required this.washerName,
    required this.price,
    required this.durationMinutes,
    this.plan,
    required this.sensor,
    required this.capacity,
    this.joining = false,
    this.leaving = false,
    required this.onBook,
    required this.onStartWash,
    this.onLeave,
    required this.onRetry,
    required this.onOtherMachines,
    required this.onSensor,
    required this.onTimePassed,
  });

  static final _hm = DateFormat('HH:mm');
  String _at(DateTime d) => t.translate('${_hm.format(d)} น.', _hm.format(d));
  String get _turnTh => AppConstants.durationLabel(AppConstants.queueTurn);
  String get _turnEn => AppConstants.durationLabel(AppConstants.queueTurn, thai: false);
  static int get _max => AppConstants.maxQueuePerWasher;

  double _ratio(DateTime? from, DateTime to, DateTime now) {
    if (from == null) return 0;
    final total = to.difference(from).inSeconds;
    if (total <= 0) return 1;
    return now.difference(from).inSeconds / total;
  }

  @override
  Widget build(BuildContext context) {
    final gutter = AppSpace.gutterOf(context);
    final v = state;
    Widget body;
    List<Widget> actions;

    if (error) {
      body = StepCard(
        tone: StepCardTone.paused,
        children: [
          _PausedBody(
            icon: Icons.cloud_off_rounded,
            tone: StatusTone.offline,
            title: t.translate('โหลดคิวไม่สำเร็จ', 'Failed to load queue'),
            message: t.translate('ตรวจสอบอินเทอร์เน็ตแล้วลองใหม่อีกครั้ง', 'Check your connection and try again'),
          ),
        ],
      );
      actions = [PrimaryButton(label: t.translate('ลองใหม่', 'Try again'), icon: Icons.refresh_rounded, onPressed: onRetry)];
    } else if (v == null) {
      body = const StackSkeleton();
      actions = const [];
    } else {
      final p = _parts(context, v);
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StepStack(
            current: v.mode == QueueMode.unavailable ? 0 : v.step,
            caption: v.mode == QueueMode.unavailable
                ? t.translate('หยุดชั่วคราว', 'Paused')
                : t.translate('ขั้นที่ ${v.step} จาก 4', 'Step ${v.step} of 4'),
            done: [
              if (v.booked) DoneStepData(t.translate('จองคิวแล้ว', 'Booked'), v.myCreated == null ? null : _at(v.myCreated!)),
              if (v.isTurn)
                DoneStepData(t.translate('รอคิวเสร็จ', 'Wait complete'),
                    (v.myTurnStarted ?? v.myCreated) == null ? null : _at((v.myTurnStarted ?? v.myCreated)!)),
            ],
            contentKey: '${v.mode}-${v.booked}',
            front: StepCard(tone: p.tone, title: p.title, chip: p.chip, children: p.children),
            peeks: p.peeks,
            hintNext: p.hintNext,
            nextHint: p.nextHint,
          ),
          if (p.clothes) ...[
            const SizedBox(height: AppSpace.xl),
            _ClothesCard(
              stream: sensor,
              capacity: capacity,
              isBusy: v.isBusy,
              clothesDetected: v.clothesDetected,
              t: t,
              onTap: onSensor,
            ),
          ],
        ],
      );
      actions = p.actions;
    }

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(gutter, 4, gutter, AppSpace.xxl),
            physics: const BouncingScrollPhysics(),
            children: [body],
          ),
        ),
        if (actions.isNotEmpty) BottomActionBar(children: actions),
      ],
    );
  }

  /// เนื้อหาการ์ดหน้า + ปุ่มล่าง ของแต่ละสถานะ (Docs/Queue/Queue_UI_Plan_Stepper.md ข้อ 3)
  _Parts _parts(BuildContext context, QueueViewState v) {
    final now = DateTime.now();
    final maxTh = AppConstants.durationLabel(AppConstants.maxContinuous);
    final maxEn = AppConstants.durationLabel(AppConstants.maxContinuous, thai: false);
    final restTh = AppConstants.durationLabel(AppConstants.rest);
    final restEn = AppConstants.durationLabel(AppConstants.rest, thai: false);
    final restNote = t.translate('รวมเวลาพักเครื่อง $restTh แล้ว (ใช้ต่อเนื่องได้ไม่เกิน $maxTh)',
        'Includes a $restEn machine rest (max $maxEn continuous use)');
    final stepChip = Align(alignment: Alignment.centerLeft, child: StepChip(kind: StepChipKind.step, label: t.translate('จองคิว', 'Book')));
    final step1Hint = t.translate('ถัดไป: รอคิว → ถึงคิว → ซัก', 'Next: wait → your turn → wash');

    // ตัวอย่างการจองจริง (D3) — ยังไม่โหลด = ใช้ค่าประมาณของเครื่องนี้
    final slot = (plan != null && plan!.slots.isNotEmpty) ? plan!.slots.first : null;
    final previewPos = slot?.position ?? v.queueLength + 1;
    final previewEta = slot == null ? v.etaAt : (slot.startNow ? now : slot.start);
    final otherName = slot != null && slot.washerId != washerId ? slot.washerName : null;
    final String? noSlot = plan != null && plan!.slots.isEmpty
        ? (plan!.remaining == 0
            ? t.translate('คุณจองครบทุกเครื่องในหอนี้แล้ว', 'You already booked every machine in this dorm')
            : t.translate('ตอนนี้ทุกเครื่องในหอคิวเต็ม', 'Every machine in this dorm is full right now'))
        : null;

    Widget machineChip() {
      if (v.isBusy) return StepChip(kind: StepChipKind.washing, label: t.translate('เครื่องกำลังซัก', 'Washing'));
      if (v.restUntil != null) return StepChip(kind: StepChipKind.rest, label: t.translate('เครื่องพัก', 'Resting'));
      return StepChip(kind: StepChipKind.waitingHead, label: t.translate('รอคิวแรกมาเริ่ม', 'First in line starting'));
    }

    final leave = leaving ? null : onLeave;
    final cancel = DangerButton(label: t.translate('ยกเลิกคิว', 'Leave queue'), onPressed: leave);
    final cancelSmall = DangerButton(label: t.translate('ยกเลิกคิว', 'Leave queue'), onPressed: leave, compact: true);
    const white = Colors.white;

    switch (v.mode) {
      // (8) ปิดปรับปรุง / ขาดการเชื่อมต่อ — หยุดชั่วคราว
      case QueueMode.unavailable:
        final m = v.isMaintenance;
        return _Parts(
          tone: StepCardTone.paused,
          chip: m
              ? StepChip(kind: StepChipKind.maint, label: t.translate('ปิดปรับปรุง', 'Maintenance'))
              : StepChip(kind: StepChipKind.offline, label: t.translate('ออฟไลน์', 'Offline')),
          children: [
            _PausedBody(
              icon: m ? Icons.build_outlined : Icons.wifi_off_rounded,
              tone: m ? StatusTone.maint : StatusTone.offline,
              title: m ? t.translate('เครื่องปิดปรับปรุง', 'Under maintenance') : t.translate('เครื่องขาดการเชื่อมต่อ', 'Machine offline'),
              message: t.translate('ตอนนี้ยังจองคิวเครื่องนี้ไม่ได้ ลองเครื่องอื่นในหอนี้', "This machine can't be booked right now. Try another one in this dorm."),
              extra: v.booked ? t.translate('คุณยังอยู่ในคิวที่ ${v.position} ของเครื่องนี้', "You're still #${v.position} in this machine's queue") : null,
            ),
          ],
          actions: [
            PrimaryButton(label: t.translate('ดูเครื่องอื่นในหอ', 'See other machines'), icon: Icons.local_laundry_service_outlined, onPressed: onOtherMachines),
            if (v.booked) cancelSmall,
          ],
          peeks: 0,
          clothes: false,
        );

      // (1) เครื่องว่าง · ยังไม่จอง
      case QueueMode.free:
        return _Parts(
          tone: StepCardTone.preview,
          title: stepChip,
          chip: StepChip(kind: StepChipKind.free, label: t.translate('เครื่องว่าง', 'Free')),
          children: [
            StatSplit(
              leftLabel: t.translate('รอคิวอยู่', 'Waiting'),
              leftValue: '0',
              leftUnit: t.translate('คน', 'ppl'),
              rightLabel: t.translate('ซักได้', 'Wash'),
              rightValue: t.translate('ตอนนี้', 'Now'),
              rightSub: '฿$price · ${t.translate('$durationMinutes นาที', '$durationMinutes min')}',
            ),
            NoteRow(
              icon: Icons.event_available_outlined,
              text: t.translate('หรือจองไว้ก่อน แล้วมาเริ่มซักภายใน $_turnTh', 'Or reserve it and start within $_turnEn'),
            ),
          ],
          actions: [
            PrimaryButton(label: t.translate('เริ่มซักผ้าเลย', 'Start washing'), icon: Icons.play_arrow_rounded, onPressed: onStartWash),
            SoftButton(label: t.translate('จองไว้ก่อน (มาภายใน $_turnTh)', 'Reserve ($_turnEn)'), onPressed: joining ? null : onBook),
          ],
          peeks: 1,
          nextHint: t.translate('ถัดไป: ซัก (ไม่ต้องรอคิว)', 'Next: wash (no queue)'),
          clothes: true,
        );

      // (2) จองคิวได้ (กำลังซัก / มีคิว 1–4)
      case QueueMode.canJoin:
        final finish = v.finishTime;
        return _Parts(
          tone: StepCardTone.preview,
          title: stepChip,
          chip: v.isBusy
              ? StepChip(kind: StepChipKind.washing, label: t.translate('กำลังซัก', 'Washing'))
              : StepChip(kind: StepChipKind.waitingHead, label: t.translate('รอคิวแรกมาเริ่ม', 'First in line starting')),
          children: [
            StatSplit(
              leftLabel: t.translate('ถ้าจองตอนนี้ ได้คิวที่', 'Book now, spot'),
              leftValue: '$previewPos',
              rightLabel: t.translate('ซักได้ประมาณ', 'Wash around'),
              rightValue: _at(previewEta),
              rightSub: otherName != null
                  ? t.translate('ที่$otherName', 'at $otherName')
                  : (v.queueLength > 0 ? t.translate('มี ${v.queueLength} คิวรออยู่', '${v.queueLength} waiting') : null),
            ),
            StepProgressBar(value: v.queueLength / _max),
            Text(
              t.translate('คิวเครื่องนี้ ${v.queueLength} / $_max', 'This machine ${v.queueLength} / $_max') +
                  (finish != null ? t.translate(' · รอบนี้เสร็จ ${_at(finish)}', ' · this cycle ends ${_at(finish)}') : ''),
              style: AppText.caption.copyWith(color: context.sak.text3),
            ),
            if (noSlot != null)
              NoteRow(icon: Icons.info_outline_rounded, text: noSlot)
            else if (v.restAhead)
              NoteRow(icon: Icons.coffee_outlined, text: restNote),
          ],
          actions: [
            PrimaryButton(
              label: t.translate('จองคิว (ซักได้ ${_at(previewEta)})', 'Book (wash ~${_at(previewEta)})'),
              icon: Icons.add_rounded,
              onPressed: onBook,
              busy: joining,
            ),
          ],
          peeks: 2,
          nextHint: step1Hint,
          clothes: false,
        );

      // (3) คิวเต็ม
      case QueueMode.full:
        return _Parts(
          tone: StepCardTone.preview,
          title: stepChip,
          chip: StepChip(kind: StepChipKind.full, label: t.translate('เต็ม ${v.queueLength}/$_max', 'Full ${v.queueLength}/$_max')),
          children: [
            StatSplit(
              leftLabel: t.translate('คิวเครื่องนี้', 'This machine'),
              leftValue: '${v.queueLength}',
              leftUnit: '/ $_max',
              rightLabel: slot != null ? t.translate('จองตอนนี้ ซักได้ประมาณ', 'Book now, wash around') : t.translate('เครื่องนี้ว่างคิวประมาณ', 'This machine frees up'),
              rightValue: _at(slot != null ? previewEta : v.etaAt),
              rightSub: slot != null ? t.translate('ที่${slot.washerName} · คิวที่ ${slot.position}', 'at ${slot.washerName} · spot ${slot.position}') : null,
            ),
            NoteRow(
              icon: Icons.groups_outlined,
              maxLines: 3,
              text: noSlot ??
                  t.translate('เครื่องนี้รับได้สูงสุด $_max คิว กดจอง แล้วระบบจะหาเครื่องอื่นในหอที่ได้ซักเร็วที่สุดให้',
                      'Max $_max per machine. Book and we pick the soonest machine in this dorm.'),
            ),
          ],
          actions: [
            PrimaryButton(label: t.translate('จองคิว · ให้ระบบหาเครื่องให้', 'Book · find me a machine'), icon: Icons.groups_outlined, onPressed: onBook, busy: joining),
          ],
          peeks: 2,
          nextHint: step1Hint,
          clothes: false,
        );

      // (4) อยู่ในคิว
      case QueueMode.waiting:
        return _Parts(
          tone: StepCardTone.committed,
          title: StepCardTitle(t.translate('รอคิว', 'In queue'), onDark: true),
          chip: machineChip(),
          children: [
            StatSplit(
              leftLabel: t.translate('คิวของคุณ', 'Your spot'),
              leftValue: '${v.position}',
              rightLabel: t.translate('ซักได้ประมาณ', 'Wash around'),
              rightValue: _at(v.etaAt),
              rightSub: t.translate('อีก ${v.position - 1} คิวก่อนถึงคุณ', '${v.position - 1} ahead of you'),
              onDark: true,
            ),
            SecondTicker(builder: (_, n) => StepProgressBar(value: _ratio(v.myCreated, v.etaAt, n), onDark: true)),
            NoteRow(
              icon: Icons.notifications_none_rounded,
              onDark: true,
              maxLines: 3,
              text: v.restAhead ? restNote : t.translate('ไม่ต้องรอหน้าเครื่อง เราจะแจ้งเตือนเมื่อถึงคิว', "No need to wait here. We'll notify you"),
            ),
          ],
          actions: [cancel],
          peeks: 2,
          nextHint: t.translate('ถัดไป: ถึงคิว → ซัก', 'Next: your turn → wash'),
          clothes: true,
        );

      // (5) คิวถัดไป (เครื่องยังซักอยู่)
      case QueueMode.next:
        final finish = v.finishTime;
        return _Parts(
          tone: StepCardTone.committed,
          title: StepCardTitle(t.translate('คุณเป็นคิวถัดไป!', "You're next!"), large: true, onDark: true),
          chip: machineChip(),
          children: [
            StatSplit(
              leftLabel: t.translate('คิวของคุณ', 'Your spot'),
              leftValue: '${v.position}',
              rightLabel: t.translate('ซักได้ประมาณ', 'Wash around'),
              rightValue: _at(v.etaAt),
              rightSub: finish != null ? t.translate('เครื่องจะว่างประมาณ ${_at(finish)}', 'Machine frees ~${_at(finish)}') : null,
              onDark: true,
            ),
            if (finish != null)
              SecondTicker(
                builder: (_, n) => StepProgressBar(
                  value: _ratio(finish.subtract(Duration(minutes: durationMinutes)), finish, n),
                  onDark: true,
                ),
              ),
            NoteRow(
              icon: Icons.notifications_none_rounded,
              onDark: true,
              maxLines: 3,
              text: v.restAhead
                  ? restNote
                  : t.translate('พอเครื่องว่าง คุณมีเวลา $_turnTh เริ่มซัก · เราจะแจ้งเตือน', "When it's free you have $_turnEn to start · we'll notify you"),
            ),
          ],
          actions: [cancel],
          peeks: 2,
          hintNext: true,
          nextHint: t.translate('ถัดไป: ถึงคิว → ซัก', 'Next: your turn → wash'),
          clothes: true,
        );

      // (7) ถึงคิว
      case QueueMode.myTurnTimed:
      case QueueMode.myTurn:
        final exp = v.mode == QueueMode.myTurnTimed ? v.myExpiresAt : null;
        final go = t.translate('ไปที่$washerName แล้วกด "เริ่มซักผ้า"', 'Go to $washerName and tap "Start washing"');
        return _Parts(
          tone: StepCardTone.action,
          title: StepCardTitle(t.translate('ถึงคิวของคุณแล้ว!', "It's your turn!"), large: true, onDark: true),
          chip: exp == null
              ? StepChip(kind: StepChipKind.turn, label: t.translate('ถึงคิวคุณ', 'Your turn'))
              : SecondTicker(
                  builder: (_, n) => exp.difference(n).inSeconds < 60
                      ? StepChip(kind: StepChipKind.hurry, label: t.translate('ใกล้หมดเวลา', 'Almost out of time'))
                      : StepChip(kind: StepChipKind.turn, label: t.translate('ถึงคิวคุณ', 'Your turn')),
                ),
          children: exp == null
              ? [NoteRow(icon: Icons.touch_app_outlined, onDark: true, text: t.translate('$go ได้เลย', go))]
              : [
                  Column(
                    children: [
                      Text(t.translate('เหลือเวลาเริ่มซัก', 'Time left to start'), style: AppText.caption.copyWith(color: AppColors.onPrimaryMuted)),
                      CountdownText(
                        until: exp,
                        onDone: onTimePassed,
                        style: AppText.display.copyWith(color: white),
                        semanticsLabel: (d) => t.translate('เหลือเวลาเริ่มซักประมาณ ${d.inMinutes} นาที', 'About ${d.inMinutes} min left to start'),
                      ),
                    ],
                  ),
                  SecondTicker(
                    builder: (_, n) => StepProgressBar(value: exp.difference(n).inSeconds / AppConstants.queueTurn.inSeconds, onDark: true),
                  ),
                  Text(
                    t.translate('$go · ไม่เริ่มภายใน ${_at(exp)} คิวจะส่งต่อ', '$go · if not started by ${_at(exp)}, your spot passes on'),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption.copyWith(color: AppColors.onPrimaryMuted),
                  ),
                ],
          actions: [
            UrgentButton(
              label: t.translate('เริ่มซักผ้า', 'Start washing'),
              withTime: exp == null ? null : (s) => t.translate('เริ่มซักผ้า · เหลือ $s', 'Start washing · $s left'),
              until: exp,
              onPressed: onStartWash,
            ),
            cancelSmall,
          ],
          peeks: 1,
          nextHint: t.translate('ถัดไป: ซัก', 'Next: wash'),
          clothes: true,
        );

      // (6) เครื่องพัก
      case QueueMode.resting:
        final ru = v.restUntil ?? now;
        final progress = SecondTicker(
          until: ru,
          onDone: onTimePassed,
          builder: (_, n) => StepProgressBar(value: 1 - ru.difference(n).inSeconds / AppConstants.rest.inSeconds, onDark: v.booked),
        );
        if (!v.booked) {
          return _Parts(
            tone: StepCardTone.preview,
            title: stepChip,
            chip: StepChip(kind: StepChipKind.rest, label: t.translate('พักเครื่อง', 'Resting')),
            children: [
              SecondTicker(
                builder: (_, n) => StatSplit(
                  leftLabel: t.translate('พักอีก', 'Rest left'),
                  leftValue: formatMmss(ru.difference(n).inSeconds),
                  rightLabel: t.translate('ใช้ได้อีกครั้ง', 'Available'),
                  rightValue: _at(ru),
                  rightSub: t.translate('ใช้งานต่อเนื่องครบ $maxTh แล้ว', 'Used for $maxEn straight'),
                  semanticsLabel: t.translate('เครื่องพักถึง ${_at(ru)}', 'Resting until ${_at(ru)}'),
                ),
              ),
              progress,
              NoteRow(
                icon: Icons.notifications_none_rounded,
                text: t.translate('จองไว้ก่อนได้ พักเสร็จระบบจะเรียกคิวแรก', 'You can book now. The first in line is called after the rest'),
              ),
            ],
            actions: [
              PrimaryButton(label: t.translate('จองไว้ก่อน (ซักได้ ${_at(ru)})', 'Book (from ${_at(ru)})'), icon: Icons.add_rounded, onPressed: onBook, busy: joining),
            ],
            peeks: 2,
            nextHint: step1Hint,
            clothes: true,
          );
        }
        return _Parts(
          tone: StepCardTone.committed,
          title: StepCardTitle(t.translate('รอคิว', 'In queue'), onDark: true),
          chip: StepChip(kind: StepChipKind.rest, label: t.translate('เครื่องพัก', 'Resting')),
          children: [
            StatSplit(
              leftLabel: t.translate('คิวของคุณ', 'Your spot'),
              leftValue: '${v.position}',
              rightLabel: t.translate('ซักได้ประมาณ', 'Wash around'),
              rightValue: _at(ru),
              rightSub: t.translate('ใช้งานต่อเนื่องครบ $maxTh แล้ว', 'Used for $maxEn straight'),
              onDark: true,
            ),
            progress,
            NoteRow(
              icon: Icons.notifications_none_rounded,
              onDark: true,
              maxLines: 3,
              text: t.translate('คุณเป็นคิวแรก พักเสร็จเราจะแจ้งเตือน แล้วมีเวลา $_turnTh เริ่มซัก',
                  "You're first. We'll notify you, then you have $_turnEn to start"),
            ),
          ],
          actions: [cancel],
          peeks: 2,
          hintNext: true,
          nextHint: t.translate('ถัดไป: ถึงคิว → ซัก', 'Next: your turn → wash'),
          clothes: true,
        );
    }
  }
}

/// ส่วนประกอบของการ์ดหน้า 1 สถานะ
class _Parts {
  final StepCardTone tone;
  final Widget? title;
  final Widget? chip;
  final List<Widget> children;
  final List<Widget> actions;
  final int peeks;
  final bool hintNext;
  final String? nextHint;
  final bool clothes;
  const _Parts({
    required this.tone,
    this.title,
    this.chip,
    required this.children,
    required this.actions,
    required this.peeks,
    this.hintNext = false,
    this.nextHint,
    required this.clothes,
  });
}

/// เนื้อหาการ์ด "หยุดชั่วคราว" (ปิดปรับปรุง / ขาดการเชื่อมต่อ / โหลดไม่สำเร็จ)
class _PausedBody extends StatelessWidget {
  final IconData icon;
  final StatusTone tone;
  final String title;
  final String message;
  final String? extra;
  const _PausedBody({required this.icon, required this.tone, required this.title, required this.message, this.extra});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final c = tk.tone(tone);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: c.background, shape: BoxShape.circle),
          child: Icon(icon, color: c.foreground),
        ),
        const SizedBox(height: AppSpace.md),
        Semantics(header: true, child: Text(title, style: AppText.h2.copyWith(color: tk.ink))),
        const SizedBox(height: AppSpace.xs),
        Text(message, style: AppText.body.copyWith(color: tk.text2)),
        if (extra != null) ...[
          const SizedBox(height: AppSpace.sm),
          Text(extra!, style: AppText.body.copyWith(color: tk.ink, fontWeight: FontWeight.w600)),
        ],
      ],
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
