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
import 'hero_kit.dart';
import 'dormitory_detail_screen.dart';
import 'queue_service.dart';
import 'queue_view_state.dart';
import 'sensor_service.dart';
import 'step_stack.dart';
import 'wash_screen.dart';

/// คิวของเครื่องซักผ้า 1 เครื่อง — ดีไซน์แบบ 4 "การ์ดซ้อนตามขั้นตอน"
/// แผน: Docs/Queue/Queue_UI_Plan_Stepper.md · Firestore: WASHER/{id}/QUEUE/{uid}
///
/// QueueScreen  = ต่อ Firebase (stream เครื่อง/คิว/เซนเซอร์, ตัวอย่างการจอง, การกดปุ่ม)
/// QueueView    = แสดงผลอย่างเดียวจาก QueueViewState (ใช้ซ้ำในหน้า gallery: lib/dev/queue_gallery_main.dart)
///
/// สำรับ: ขั้นที่ 1 จองคิว → 2 รอคิว → 3 ถึงคิว → 4 ซัก (WashScreen)
/// การ์ดหน้า 4 บทบาท: preview (ขาว) · committed (ฟ้า) · action (ฟ้า + วงเหลือง) · paused (ขอบประ)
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
    await openDormBooking(context, dormId: widget.dormitoryId, dormName: dormName);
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
          onSensor: () {}, // ตัดทางเข้าหน้า 17 (laundry_sensor_screen.dart เก็บไว้ debug)
          onHelp: () => _showHowItWorks(t),
          topBar: _TopBar(washerId: widget.washerId, washerName: widget.washerName, uid: uid, t: t, onHelp: () => _showHowItWorks(t)),
          onTimePassed: () {
            if (mounted) setState(() {});
          },
        );

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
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
// QueueView — แสดงผลอย่างเดียว (ไม่อ่าน Firebase) · Hero A (mockup 13)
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
  final Stream<LiveSensorData> sensor; // คงไว้ให้ gallery (หน้า 13 ไม่แสดงค่าเซนเซอร์แล้ว)
  final Future<double?> capacity;
  final bool joining;
  final bool leaving;
  final VoidCallback onBook;
  final VoidCallback onStartWash;
  final VoidCallback? onLeave;
  final VoidCallback onRetry;
  final VoidCallback onOtherMachines;
  final VoidCallback onSensor; // ไม่ใช้แล้ว (ตัดหน้า 17 ตรวจผ้าในเครื่อง)
  final VoidCallback onTimePassed; // ถึงเวลาที่สถานะควรเปลี่ยนเอง (พักเสร็จ / หมดเวลา)
  final VoidCallback? onHelp;

  /// แถบบนใน Hero (QueueScreen ส่งแบบสลับเครื่องได้) — null = ย้อนกลับ + ชื่อเครื่อง
  final Widget? topBar;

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
    this.onHelp,
    this.topBar,
  });

  static final _hm = DateFormat('HH:mm');
  String _at(DateTime d) => t.translate('${_hm.format(d)} น.', _hm.format(d));
  String get _turnTh => AppConstants.durationLabel(AppConstants.queueTurn);
  String get _turnEn => AppConstants.durationLabel(AppConstants.queueTurn, thai: false);
  static int get _max => AppConstants.maxQueuePerWasher;

  @override
  Widget build(BuildContext context) {
    final bar = topBar ??
        HeroTopBar(
          leading: HeroIconButton.back(context),
          title: t.translate('คิว · $washerName', 'Queue · $washerName'),
          trailing: onHelp == null ? null : HeroIconButton(Icons.info_outline_rounded, tooltip: t.translate('คิวทำงานยังไง', 'How it works'), onTap: onHelp),
        );
    final v = state;
    final _QParts p;
    if (error) {
      p = _QParts(
        step: 0,
        heroHeight: 300,
        chip: HeroChip(t.translate('โหลดไม่สำเร็จ', 'Could not load'), dotColor: AppColors.onPrimaryMuted),
        center: _HeroMessage(
          title: t.translate('โหลดคิวไม่สำเร็จ', 'Failed to load queue'),
          message: t.translate('ตรวจสอบอินเทอร์เน็ตแล้วลองใหม่อีกครั้ง', 'Check your connection and try again'),
        ),
        actions: [PrimaryButton(label: t.translate('ลองใหม่', 'Try again'), icon: Icons.refresh_rounded, onPressed: onRetry)],
      );
    } else if (v == null) {
      p = const _QParts(
        step: 0,
        heroHeight: 300,
        center: Padding(
          padding: EdgeInsets.only(top: 40),
          child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)),
        ),
        actions: [],
      );
    } else {
      p = _parts(context, v);
    }

    return HeroPage(
      heroHeight: p.heroHeight,
      overlap: p.card == null ? 0 : 32,
      hero: Column(
        children: [
          bar,
          const SizedBox(height: 12),
          StepBar4(current: p.step),
          const SizedBox(height: 14),
          if (p.chip != null) ...[p.chip!, const SizedBox(height: 14)],
          p.center,
        ],
      ),
      bottom: p.actions.isEmpty ? null : BottomCta(children: p.actions),
      children: [
        if (p.card != null) OverlapCard(child: p.card!) else const SizedBox(height: 16),
        if (p.notes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: p.notes),
          ),
      ],
    );
  }

  /// เนื้อหา Hero + การ์ด + ปุ่มล่าง ของแต่ละสถานะ (กติกาจาก QueueViewState เดิม)
  _QParts _parts(BuildContext context, QueueViewState v) {
    final tk = context.sak;
    final now = DateTime.now();
    final maxTh = AppConstants.durationLabel(AppConstants.maxContinuous);
    final maxEn = AppConstants.durationLabel(AppConstants.maxContinuous, thai: false);
    final restTh = AppConstants.durationLabel(AppConstants.rest);
    final restEn = AppConstants.durationLabel(AppConstants.rest, thai: false);
    final restNote = t.translate('รวมเวลาพักเครื่อง $restTh แล้ว (ใช้ต่อเนื่องได้ไม่เกิน $maxTh)',
        'Includes a $restEn machine rest (max $maxEn continuous use)');
    final notifyLine = InfoLine(Icons.notifications_none_rounded,
        t.translate('เราจะแจ้งเตือนเมื่อใกล้ถึงคิว ไม่ต้องรอหน้าเครื่อง', "We'll notify you before your turn — no need to wait here"));
    final warnColor = tk.isDark ? tk.tone(StatusTone.warn).foreground : AppColors.onHighlight;
    final clothesLine = (v.clothesDetected && !v.isBusy)
        ? InfoLine(Icons.checkroom_outlined, t.translate('ยังมีผ้าของรอบก่อนอยู่ในเครื่อง', 'Laundry from the last cycle is still inside'),
            iconColor: warnColor)
        : null;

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

    final leave = leaving ? null : onLeave;
    final cancel = DangerButton(label: t.translate('ยกเลิกคิว', 'Leave queue'), onPressed: leave);
    final cancelSmall = DangerButton(label: t.translate('ยกเลิกคิว', 'Leave queue'), onPressed: leave, compact: true);
    Widget queueCard({bool preview = false}) => _QueueLine(
          t: t,
          length: v.queueLength,
          mine: v.booked ? v.position : (preview ? previewPos : 0),
          preview: preview,
          busy: v.isBusy,
        );
    Widget etaText(String text) => Text(text,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white, fontFeatures: AppText.tabular));
    Widget sub(String text) => Text(text,
        textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted));

    switch (v.mode) {
      // (8) ปิดปรับปรุง / ขาดการเชื่อมต่อ
      case QueueMode.unavailable:
        final m = v.isMaintenance;
        return _QParts(
          step: v.booked ? 1 : 0,
          heroHeight: 320,
          chip: HeroChip(m ? t.translate('ปิดปรับปรุง', 'Maintenance') : t.translate('ออฟไลน์', 'Offline'), dotColor: AppColors.onPrimaryMuted),
          center: _HeroMessage(
            title: m ? t.translate('เครื่องปิดปรับปรุง', 'Under maintenance') : t.translate('เครื่องขาดการเชื่อมต่อ', 'Machine offline'),
            message: t.translate('ตอนนี้ยังจองคิวเครื่องนี้ไม่ได้ ลองเครื่องอื่นในหอนี้', "This machine can't be booked right now. Try another one in this dorm."),
          ),
          notes: [
            if (v.booked)
              InfoLine(Icons.confirmation_number_outlined,
                  t.translate('คุณยังอยู่ในคิวที่ ${v.position} ของเครื่องนี้', "You're still #${v.position} in this machine's queue")),
          ],
          actions: [
            PrimaryButton(label: t.translate('ดูเครื่องอื่นในหอ', 'See other machines'), onPressed: onOtherMachines),
            if (v.booked) cancelSmall,
          ],
        );

      // (1) เครื่องว่าง · ยังไม่จอง
      case QueueMode.free:
        return _QParts(
          step: 0,
          heroHeight: 320,
          chip: HeroChip(t.translate('เครื่องว่าง · $washerName', 'Free · $washerName'), dotColor: AppColors.heroDot),
          center: Column(children: [
            sub(t.translate('ซักได้', 'You can wash')),
            CountdownBig(t.translate('ตอนนี้', 'Now'), fontSize: 52, color: Colors.white),
          ]),
          card: StatGrid(card: false, items: [
            StatItem(t.translate('ราคา', 'Price'), '฿$price'),
            StatItem(t.translate('เวลาซัก', 'Duration'), t.translate('$durationMinutes น.', '$durationMinutes min')),
            StatItem(t.translate('รอคิว', 'Waiting'), t.translate('0 คน', '0')),
          ]),
          notes: [
            InfoLine(Icons.event_available_outlined, t.translate('หรือจองไว้ก่อน แล้วมาเริ่มซักภายใน $_turnTh', 'Or reserve it and start within $_turnEn')),
            ?clothesLine,
          ],
          actions: [
            PrimaryButton(label: t.translate('เริ่มซักผ้าเลย', 'Start washing'), onPressed: onStartWash),
            OutlineCtaButton(label: t.translate('จองไว้ก่อน (มาภายใน $_turnTh)', 'Reserve ($_turnEn)'), onPressed: joining ? null : onBook),
          ],
        );

      // (2) จองคิวได้ · (3) คิวเต็ม
      case QueueMode.canJoin:
      case QueueMode.full:
        final full = v.mode == QueueMode.full;
        final finish = v.finishTime;
        return _QParts(
          step: 0,
          heroHeight: 420,
          chip: full
              ? HeroChip(t.translate('คิวเต็ม ${v.queueLength}/$_max', 'Full ${v.queueLength}/$_max'))
              : v.isBusy
                  ? HeroChip(t.translate('กำลังซัก · $washerName', 'Washing · $washerName'), dotColor: AppColors.heroDot)
                  : HeroChip(t.translate('รอคิวแรกมาเริ่ม', 'First in line starting')),
          center: Column(children: [
            _QueueRing(label: t.translate('ถ้าจองได้คิวที่', 'Book now, spot'), value: '$previewPos'),
            const SizedBox(height: 12),
            sub(otherName != null ? t.translate('ระบบจะจองที่$otherName', 'We will book $otherName') : t.translate('ถ้าจองตอนนี้', 'If you book now')),
            etaText(t.translate('ซักได้ประมาณ ${_at(previewEta)}', 'Wash around ${_at(previewEta)}')),
          ]),
          card: queueCard(preview: !full && otherName == null),
          notes: [
            if (finish != null) InfoLine(Icons.schedule_rounded, t.translate('รอบนี้เสร็จ ${_at(finish)}', 'This cycle ends ${_at(finish)}')),
            if (full && noSlot == null)
              InfoLine(Icons.groups_outlined,
                  t.translate('เครื่องนี้รับได้สูงสุด $_max คิว กดจอง แล้วระบบจะหาเครื่องอื่นในหอที่ได้ซักเร็วที่สุดให้',
                      'Max $_max per machine. Book and we pick the soonest machine in this dorm.')),
            if (noSlot != null)
              InfoLine(Icons.info_outline_rounded, noSlot)
            else if (v.restAhead)
              InfoLine(Icons.coffee_outlined, restNote),
            notifyLine,
          ],
          actions: [
            PrimaryButton(
              label: full
                  ? t.translate('จองคิว · ให้ระบบหาเครื่องให้', 'Book · find me a machine')
                  : t.translate('จองคิว (ซักได้ ${_at(previewEta)})', 'Book (wash ~${_at(previewEta)})'),
              onPressed: onBook,
              busy: joining,
            ),
          ],
        );

      // (4) อยู่ในคิว · (5) คิวถัดไป
      case QueueMode.waiting:
      case QueueMode.next:
        final finish = v.finishTime;
        final ahead = v.position - 1;
        return _QParts(
          step: 1,
          heroHeight: 420,
          chip: HeroChip(v.mode == QueueMode.next
              ? t.translate('คุณเป็นคิวถัดไป · $washerName', "You're next · $washerName")
              : t.translate('กำลังรอคิว · $washerName', 'Waiting · $washerName')),
          center: Column(children: [
            _QueueRing(label: t.translate('คิวที่', 'Spot'), value: '${v.position}'),
            const SizedBox(height: 12),
            sub(ahead > 0
                ? t.translate('อีก $ahead คิวก่อนถึงคุณ', '$ahead ahead of you')
                : (finish != null ? t.translate('เครื่องจะว่างประมาณ ${_at(finish)}', 'Machine frees ~${_at(finish)}') : t.translate('คุณเป็นคิวแรก', "You're first"))),
            etaText(t.translate('ซักได้ประมาณ ${_at(v.etaAt)}', 'Wash around ${_at(v.etaAt)}')),
          ]),
          card: queueCard(),
          notes: [
            if (v.restAhead) InfoLine(Icons.coffee_outlined, restNote),
            if (v.mode == QueueMode.next)
              InfoLine(Icons.notifications_none_rounded,
                  t.translate('พอเครื่องว่าง คุณมีเวลา $_turnTh เริ่มซัก · เราจะแจ้งเตือน', "When it's free you have $_turnEn to start · we'll notify you"))
            else
              notifyLine,
          ],
          actions: [cancel],
        );

      // (7) ถึงคิว
      case QueueMode.myTurnTimed:
      case QueueMode.myTurn:
        final exp = v.mode == QueueMode.myTurnTimed ? v.myExpiresAt : null;
        final go = t.translate('ไปที่$washerName แล้วกด "เริ่มซักผ้า"', 'Go to $washerName and tap "Start washing"');
        return _QParts(
          step: 2,
          heroHeight: 350,
          chip: exp == null
              ? HeroChip(t.translate('ถึงคิวแล้ว', "It's your turn"))
              : SecondTicker(
                  builder: (_, n) => HeroChip(exp.difference(n).inSeconds < 60
                      ? t.translate('ใกล้หมดเวลา', 'Almost out of time')
                      : t.translate('ถึงคิวแล้ว', "It's your turn")),
                ),
          center: exp == null
              ? Column(children: [
                  const Text('', style: TextStyle(fontSize: 4)),
                  Text(t.translate('ถึงคิวของคุณแล้ว!', "It's your turn!"),
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: Colors.white)),
                  const SizedBox(height: 8),
                  sub(go),
                ])
              : Column(children: [
                  sub(t.translate('เริ่มซักภายใน', 'Start within')),
                  CountdownText(
                    until: exp,
                    onDone: onTimePassed,
                    style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w700, color: AppColors.warm, height: 1.05, letterSpacing: -1),
                    semanticsLabel: (d) => t.translate('เหลือเวลาเริ่มซักประมาณ ${d.inMinutes} นาที', 'About ${d.inMinutes} min left to start'),
                  ),
                  const SizedBox(height: 4),
                  sub(t.translate('ก่อน ${_at(exp)} ไม่งั้นคิวจะส่งต่อให้คนถัดไป', 'Before ${_at(exp)} or your spot passes on')),
                ]),
          card: StatGrid(card: false, items: [
            StatItem(t.translate('ราคา', 'Price'), '฿$price'),
            StatItem(t.translate('เวลาซัก', 'Duration'), t.translate('$durationMinutes น.', '$durationMinutes min')),
            StatItem(t.translate('คิว', 'Queue'), '${v.queueLength}/$_max'),
          ]),
          notes: [
            if (exp != null) InfoLine(Icons.touch_app_outlined, go),
            ?clothesLine,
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
        );

      // (6) เครื่องพัก
      case QueueMode.resting:
        final ru = v.restUntil ?? now;
        final restCountdown = CountdownText(
          until: ru,
          onDone: onTimePassed,
          style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w700, color: Colors.white, height: 1.1),
          semanticsLabel: (d) => t.translate('เครื่องพักอีกประมาณ ${d.inMinutes} นาที', 'Resting about ${d.inMinutes} more min'),
        );
        if (!v.booked) {
          return _QParts(
            step: 0,
            heroHeight: 350,
            chip: HeroChip(t.translate('เครื่องพัก · $washerName', 'Resting · $washerName')),
            center: Column(children: [
              sub(t.translate('พักอีก', 'Rest left')),
              restCountdown,
              const SizedBox(height: 4),
              sub(t.translate('ใช้ได้อีกครั้ง ${_at(ru)} · ใช้ต่อเนื่องครบ $maxTh แล้ว', 'Available ${_at(ru)} · used $maxEn straight')),
            ]),
            card: queueCard(),
            notes: [
              InfoLine(Icons.notifications_none_rounded,
                  t.translate('จองไว้ก่อนได้ พักเสร็จระบบจะเรียกคิวแรก', 'You can book now. The first in line is called after the rest')),
            ],
            actions: [
              PrimaryButton(label: t.translate('จองไว้ก่อน (ซักได้ ${_at(ru)})', 'Book (from ${_at(ru)})'), onPressed: onBook, busy: joining),
            ],
          );
        }
        return _QParts(
          step: 1,
          heroHeight: 420,
          chip: HeroChip(t.translate('เครื่องพัก · $washerName', 'Resting · $washerName')),
          center: Column(children: [
            _QueueRing(label: t.translate('คิวที่', 'Spot'), value: '${v.position}'),
            const SizedBox(height: 12),
            sub(t.translate('ใช้ต่อเนื่องครบ $maxTh แล้ว เครื่องพักถึง ${_at(ru)}', 'Used $maxEn straight · resting until ${_at(ru)}')),
            etaText(t.translate('ซักได้ประมาณ ${_at(ru)}', 'Wash around ${_at(ru)}')),
          ]),
          card: queueCard(),
          notes: [
            InfoLine(Icons.notifications_none_rounded,
                t.translate('คุณเป็นคิวแรก พักเสร็จเราจะแจ้งเตือน แล้วมีเวลา $_turnTh เริ่มซัก',
                    "You're first. We'll notify you, then you have $_turnEn to start")),
          ],
          actions: [cancel],
        );
    }
  }
}

/// ส่วนประกอบของหน้า 1 สถานะ
class _QParts {
  final int step; // StepBar4: 0 จองคิว · 1 รอคิว · 2 ถึงคิว · 3 ซัก
  final double heroHeight;
  final Widget? chip;
  final Widget center;
  final Widget? card;
  final List<Widget> notes;
  final List<Widget> actions;
  const _QParts({
    required this.step,
    required this.heroHeight,
    this.chip,
    required this.center,
    this.card,
    this.notes = const [],
    required this.actions,
  });
}

/// ข้อความกลาง Hero (ปิดปรับปรุง / โหลดไม่สำเร็จ)
class _HeroMessage extends StatelessWidget {
  final String title;
  final String message;
  const _HeroMessage({required this.title, required this.message});
  @override
  Widget build(BuildContext context) => Column(
        children: [
          Semantics(
            header: true,
            child: Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white)),
          ),
          const SizedBox(height: 6),
          Text(message,
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted, height: 1.45)),
        ],
      );
}

/// วงเลขคิว 140 ขอบเหลือง 3
class _QueueRing extends StatelessWidget {
  final String label;
  final String value;
  const _QueueRing({required this.label, required this.value});
  @override
  Widget build(BuildContext context) => Semantics(
        label: '$label $value',
        excludeSemantics: true,
        child: Container(
          width: 140,
          height: 140,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.warm, width: 3),
            boxShadow: [BoxShadow(color: Colors.white.withValues(alpha: 0.06), spreadRadius: 14)],
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted)),
              Text(value,
                  style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w700, color: Colors.white, height: 1.1, fontFeatures: AppText.tabular)),
            ],
          ),
        ),
      );
}

/// การ์ด "ลำดับคิว n / 5 คิว" — วงคิว 1..n (+ วงกำลังซัก) · คิวของเรา = พื้น primary
class _QueueLine extends StatelessWidget {
  final AppProvider t;
  final int length;
  final int mine; // 0 = ไม่ได้อยู่ในคิว
  final bool preview; // วงของเราเป็นตัวอย่าง (ยังไม่จอง)
  final bool busy;
  const _QueueLine({required this.t, required this.length, required this.mine, required this.preview, required this.busy});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final max = AppConstants.maxQueuePerWasher;
    final longest = length > mine ? length : mine;
    final count = longest > max ? max : (longest < 0 ? 0 : longest);
    final items = <(String, String, int)>[]; // (ในวง, ใต้วง, แบบ 0 ปกติ / 1 ของเรา / 2 กำลังซัก / 3 ตัวอย่าง)
    if (busy) items.add(('', t.translate('กำลังซัก', 'Washing'), 2));
    for (var i = 1; i <= count; i++) {
      final isMine = i == mine;
      items.add((
        '$i',
        isMine ? (preview ? t.translate('คุณ?', 'You?') : t.translate('คุณ', 'You')) : (i == 1 && !busy ? t.translate('คิวแรก', 'First') : t.translate('รอคิว', 'Waiting')),
        isMine ? (preview ? 3 : 1) : 0,
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CardTitle(
          t.translate('ลำดับคิว', 'Queue order'),
          trailing: Text(t.translate('$length / $max คิว', '$length / $max'),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: tk.text2, fontFeatures: AppText.tabular)),
        ),
        const SizedBox(height: 14),
        if (items.isEmpty)
          Text(t.translate('ยังไม่มีคิว', 'No queue yet'), style: TextStyle(fontSize: 13, color: tk.text2))
        else
          Row(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 20), child: Divider(color: tk.divider, thickness: 2))),
                _dot(context, items[i]),
              ],
            ],
          ),
      ],
    );
  }

  Widget _dot(BuildContext context, (String, String, int) it) {
    final tk = context.sak;
    final (text, label, kind) = it;
    final Color bg;
    final Color fg;
    BoxBorder? border;
    switch (kind) {
      case 1:
        bg = tk.primaryFill;
        fg = Colors.white;
      case 2:
        bg = tk.soft;
        fg = tk.onSoft;
      case 3:
        bg = tk.surface;
        fg = tk.primaryText;
        border = Border.all(color: tk.primaryText, width: 2);
      default:
        bg = tk.isDark ? tk.soft : AppColors.neutralSoft;
        fg = tk.text2;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle, border: border),
          child: kind == 2
              ? Icon(Icons.local_laundry_service_outlined, size: 20, color: fg)
              : Text(text, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: fg, fontFeatures: AppText.tabular)),
        ),
        const SizedBox(height: 6),
        Text(label,
            style: TextStyle(
                fontSize: 12, fontWeight: kind == 1 || kind == 2 ? FontWeight.w700 : FontWeight.w500, color: kind == 1 ? tk.primaryText : tk.text2)),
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
                leading: Icon(Icons.local_laundry_service_rounded, color: context.sak.primaryText),
                title: Text((docs[i].data()?['Washer_name'] as String?) ?? 'เครื่องซักผ้า'),
                subtitle: Text((docs[i].data()?['Washer_location'] as String?) ?? ''),
                trailing: refs[i].washerId == washerId ? Icon(Icons.check_rounded, color: context.sak.primaryText) : null,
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
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white),
      overflow: TextOverflow.ellipsis,
      maxLines: 1,
    );
    final id = uid;
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          HeroIconButton.back(context),
          const SizedBox(width: 8),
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
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(child: title),
                                const SizedBox(width: 4),
                                const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
          const SizedBox(width: 8),
          HeroIconButton(Icons.info_outline_rounded, tooltip: t.translate('คิวทำงานยังไง', 'How it works'), onTap: onHelp),
        ],
      ),
    );
  }
}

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
