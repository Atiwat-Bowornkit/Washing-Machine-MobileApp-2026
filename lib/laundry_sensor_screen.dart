import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'app_provider.dart';
import 'constants.dart';
import 'ui_kit.dart';
import 'sensor_service.dart';

/// ตรวจสอบว่ายังมีผ้าอยู่ในเครื่อง + ค่าเซนเซอร์สด
/// - Realtime Database: washers/{Washer_ID}/{current, water_flow, load_cell} (ESP32 เขียนทุก 1 วินาที)
/// - Firestore WASHER: Washer_status, Washer_finish_time
class LaundrySensorScreen extends StatelessWidget {
  final String washerId;
  final String washerName;
  final String location;

  const LaundrySensorScreen({
    super.key,
    required this.washerId,
    required this.washerName,
    required this.location,
  });

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Text(
          appProvider.translate('ตรวจผ้าในเครื่อง', 'Laundry sensor'),
          style: TextStyle(
            color: Theme.of(context).textTheme.bodyLarge?.color,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        leading: IconButton(
          icon: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.04),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.arrow_back_ios_new_rounded,
                size: 16, color: Theme.of(context).iconTheme.color),
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _StreamsHolder(
        washerId: washerId,
        builder: (context, washerStream, sensorStream) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: washerStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const AppLoadingView();
          }

          final data = snapshot.data?.data() ?? {};
          final washStatus = AppConstants.washerStatusOf(data['Washer_status']);
          final finishTime = data['Washer_finish_time'] as Timestamp?;

          return StreamBuilder<LiveSensorData>(
            stream: sensorStream,
            builder: (context, sensorSnap) {
          final sensor = sensorSnap.data ?? LiveSensorData.empty;
          final hasSensorData = sensor.hasData && !sensor.isStale;
          final weightGrams = sensor.weightKg != null ? sensor.weightKg! * 1000 : null;
          final threshold = sensor.thresholdG ?? AppConstants.loadCellEmptyThresholdGrams;
          final updatedAt = sensor.updatedAt;

          final hasLoadData = hasSensorData && sensor.hasLoadCell;
          final hasLaundry = hasLoadData && sensor.hasClothes;
          final washFinished = washStatus != AppConstants.washerBusy ||
              (finishTime != null && DateTime.now().isAfter(finishTime.toDate()));
          final forgottenLaundry = hasLaundry && washFinished && washStatus != AppConstants.washerMaintenance;

          final sensorState = !hasSensorData
              ? _SensorUiState.noData
              : !hasLoadData
                  ? _SensorUiState.noLoadCell
                  : (hasLaundry
                  ? (forgottenLaundry
                      ? _SensorUiState.leftBehind
                      : _SensorUiState.occupied)
                  : _SensorUiState.empty);

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            physics: const BouncingScrollPhysics(),
            children: [
              _buildHeroStatus(
                context: context,
                appProvider: appProvider,
                state: sensorState,
                weightGrams: weightGrams,
                isDark: isDark,
              ),
              const SizedBox(height: 20),
              _buildWeightCard(
                context: context,
                appProvider: appProvider,
                weightGrams: weightGrams,
                threshold: threshold,
                hasSensorData: hasLoadData,
                updatedAt: updatedAt,
                isDark: isDark,
              ),
              const SizedBox(height: 16),
              _buildLiveSensorsCard(context, appProvider, sensor, hasSensorData),
              const SizedBox(height: 16),
              _buildMachineMeta(appProvider, washStatus, finishTime, isDark),
              const SizedBox(height: 16),
              _buildGuideCard(context, appProvider),
              if (forgottenLaundry) ...[
                const SizedBox(height: 16),
                _buildAlertBanner(appProvider),
              ],
              const SizedBox(height: 24),
              _buildHowItWorks(appProvider, isDark),
            ],
          );
            },
          );
        },
      )),
    );
  }

  Widget _buildLiveSensorsCard(
    BuildContext context,
    AppProvider appProvider,
    LiveSensorData sensor,
    bool hasSensorData,
  ) {
    String fmt(double? v, int digits, String unit) =>
        hasSensorData && v != null ? '${v.toStringAsFixed(digits)} $unit' : '—';

    Widget tile(IconData icon, String label, String value, String note) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.06)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: AppConstants.primaryTextOf(context), size: 22),
              const SizedBox(height: 8),
              Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
              const SizedBox(height: 2),
              Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 2),
              Text(note, style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        tile(
          Icons.bolt_rounded,
          appProvider.translate('กระแสไฟ', 'Current'),
          fmt(sensor.currentA, 2, 'A'),
          hasSensorData && sensor.isRunning
              ? appProvider.translate('มอเตอร์ทำงาน', 'Running')
              : appProvider.translate('ไม่ทำงาน', 'Idle'),
        ),
        const SizedBox(width: 12),
        tile(
          Icons.water_drop_outlined,
          appProvider.translate('อัตราน้ำไหล', 'Water flow'),
          fmt(sensor.flowRateLpm, 1, 'L/min'),
          appProvider.translate('รอบนี้ ${fmt(sensor.totalVolumeL, 1, 'L')}',
              'This cycle ${fmt(sensor.totalVolumeL, 1, 'L')}'),
        ),
      ],
    );
  }

  Widget _buildHeroStatus({
    required BuildContext context,
    required AppProvider appProvider,
    required _SensorUiState state,
    required double? weightGrams,
    required bool isDark,
  }) {
    late Color color;
    late IconData icon;
    late String title;
    late String subtitle;

    switch (state) {
      case _SensorUiState.empty:
        color = AppConstants.successColor;
        icon = Icons.check_circle_rounded;
        title = appProvider.translate('เครื่องว่างจากผ้า', 'Drum is empty');
        subtitle = appProvider.translate(
          'เซนเซอร์ไม่พบน้ำหนักผ้าในถัง — พร้อมใช้งาน',
          'No laundry weight detected — ready to use',
        );
        break;
      case _SensorUiState.occupied:
        color = AppConstants.primaryTextOf(context);
        icon = Icons.dry_cleaning_rounded;
        title = appProvider.translate('พบผ้าอยู่ในเครื่อง', 'Laundry detected');
        subtitle = appProvider.translate(
          'มีน้ำหนักในถัง โปรดรอจนกว่าเจ้าของจะนำผ้าออก',
          'Weight detected in the drum — wait until laundry is removed',
        );
        break;
      case _SensorUiState.leftBehind:
        color = AppConstants.warningColor;
        icon = Icons.warning_amber_rounded;
        title = appProvider.translate('ผ้าค้างอยู่ในเครื่อง!', 'Laundry left behind!');
        subtitle = appProvider.translate(
          'ซักเสร็จแล้วแต่ยังมีผ้าอยู่ในถัง กรุณานำออก',
          'Cycle finished but laundry is still in the drum',
        );
        break;
      case _SensorUiState.noLoadCell:
        color = AppConstants.offlineColor;
        icon = Icons.scale_outlined;
        title = appProvider.translate('ยังไม่ได้ติดตั้งเซนเซอร์น้ำหนัก', 'Weight sensor not installed');
        subtitle = appProvider.translate(
          'ตรวจผ้าในเครื่องยังไม่ได้ แต่ค่ากระแสไฟและน้ำด้านล่างแสดงตามปกติ',
          'Laundry detection is unavailable, but current and water flow still work',
        );
        break;
      case _SensorUiState.noData:
        color = AppConstants.offlineColor;
        icon = Icons.sensors_off_rounded;
        title = appProvider.translate('รอข้อมูลเซนเซอร์', 'Waiting for sensor');
        subtitle = appProvider.translate(
          'ยังไม่มีค่าจาก Load Cell — ตรวจสอบการเชื่อมต่อ ESP32',
          'No Load Cell reading yet — check ESP32 connection',
        );
        break;
    }

    final fill = weightGrams == null
        ? 0.0
        : (weightGrams / 8000).clamp(0.05, 0.92); // visual fill vs ~8kg

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color, color.withValues(alpha: 0.75)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      washerName,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 22,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _DrumVisual(
                fill: state == _SensorUiState.noData || state == _SensorUiState.empty
                    ? (state == _SensorUiState.empty ? 0.08 : 0)
                    : fill,
                icon: icon,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWeightCard({
    required BuildContext context,
    required AppProvider appProvider,
    required double? weightGrams,
    required double threshold,
    required bool hasSensorData,
    required DateTime? updatedAt,
    required bool isDark,
  }) {
    final kg = hasSensorData && weightGrams != null ? weightGrams / 1000 : null;
    final thresholdKg = threshold / 1000;
    final progress = kg == null ? 0.0 : (kg / 10).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.06)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppConstants.primaryTextOf(context).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.monitor_weight_outlined,
                    color: AppConstants.primaryTextOf(context), size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      appProvider.translate('น้ำหนักจาก Load Cell', 'Load Cell weight'),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    Text(
                      updatedAt != null
                          ? appProvider.translate(
                              'อัปเดต ${DateFormat('HH:mm:ss · d/M').format(updatedAt)}',
                              'Updated ${DateFormat('HH:mm:ss · d/M').format(updatedAt)}',
                            )
                          : appProvider.translate('ยังไม่เคยอัปเดต', 'Never updated'),
                      style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
                    ),
                  ],
                ),
              ),
              Text(
                kg != null ? AppConstants.weightLabel(kg, thai: false) : '—',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppConstants.primaryTextOf(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 10,
              backgroundColor: Colors.black.withValues(alpha: 0.05),
              valueColor: AlwaysStoppedAnimation<Color>(
                kg != null && kg * 1000 >= threshold
                    ? AppConstants.warningColor
                    : AppConstants.successColor,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                appProvider.translate(
                  'มีผ้าเมื่อ ≥ ${AppConstants.weightLabel(thresholdKg)}',
                  'Laundry if ≥ ${AppConstants.weightLabel(thresholdKg, thai: false)}',
                ),
                style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
              ),
              Text(
                appProvider.translate('สเกล ~10 kg', 'Scale ~10 kg'),
                style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMachineMeta(
    AppProvider appProvider,
    int washStatus,
    Timestamp? finishTime,
    bool isDark,
  ) {
    String cycleText;
    Color cycleColor;
    if (washStatus == AppConstants.washerMaintenance) {
      cycleText = appProvider.translate('ปิดปรับปรุง', 'Maintenance');
      cycleColor = AppConstants.errorColor;
    } else if (washStatus == AppConstants.washerBusy) {
      final end = finishTime != null
          ? DateFormat('HH:mm').format(finishTime.toDate())
          : '--:--';
      cycleText = appProvider.translate('กำลังซัก · เสร็จ $end', 'Washing · ends $end');
      cycleColor = AppConstants.warningColor;
    } else {
      cycleText = appProvider.translate('วงจรซักว่าง', 'Idle cycle');
      cycleColor = AppConstants.successColor;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(Icons.location_on_outlined, size: 18, color: cycleColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              location,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: cycleColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              cycleText,
              style: TextStyle(color: cycleColor, fontWeight: FontWeight.bold, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlertBanner(AppProvider appProvider) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppConstants.warningColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppConstants.warningColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.campaign_rounded, color: AppConstants.warningColor),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              appProvider.translate(
                'ระบบแจ้งเตือนเจ้าของผ้า เจ้าของหอ และคิวถัดไปแล้ว — คิวถัดไปยังเริ่มซักได้ตามปกติ',
                'Owner, dorm owner and next in queue were notified — the next user can still start',
              ),
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: Color(0xFF92400E),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGuideCard(BuildContext context, AppProvider appProvider) {
    final items = [
      (
        Icons.sensors_rounded,
        appProvider.translate('เซนเซอร์โหลดเซลล์', 'Load Cell sensor'),
        appProvider.translate(
          'วัดน้ำหนักในถังแบบเรียลไทม์ผ่าน ESP32',
          'Measures drum weight in real time via ESP32',
        ),
      ),
      (
        Icons.rule_rounded,
        appProvider.translate('เกณฑ์ตัดสิน', 'Decision threshold'),
        appProvider.translate(
          'ต่ำกว่าเกณฑ์ = ว่าง · เท่ากับ/สูงกว่า = ยังมีผ้า',
          'Below threshold = empty · at/above = laundry present',
        ),
      ),
      (
        Icons.refresh_rounded,
        appProvider.translate('รีเฟรชอัตโนมัติ', 'Live updates'),
        appProvider.translate(
          'ESP32 ส่งค่าเซนเซอร์เข้า Realtime Database ทุก 1 วินาที',
          'ESP32 sends sensor values to Realtime Database every second',
        ),
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        children: items.map((e) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(e.$1, color: AppConstants.primaryTextOf(context), size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.$2,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14)),
                      const SizedBox(height: 2),
                      Text(e.$3,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: Theme.of(context).hintColor,
                          )),
                    ],
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildHowItWorks(AppProvider appProvider, bool isDark) {
    return Text(
      appProvider.translate(
        'ข้อมูลจาก ESP32: ACS712 (กระแสไฟ) · YF-S201 (น้ำ) · Load cell 4 ตัว + HX711 (น้ำหนัก)',
        'From ESP32: ACS712 (current) · YF-S201 (water) · 4 load cells + HX711 (weight)',
      ),
      style: TextStyle(
        fontSize: 11,
        color: isDark ? Colors.white38 : Colors.blueGrey.shade400,
        height: 1.4,
      ),
      textAlign: TextAlign.center,
    );
  }
}

enum _SensorUiState { empty, occupied, leftBehind, noData, noLoadCell }

class _DrumVisual extends StatelessWidget {
  final double fill;
  final IconData icon;

  const _DrumVisual({required this.fill, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.45), width: 3),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          ClipOval(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: FractionallySizedBox(
                heightFactor: fill.clamp(0.0, 1.0),
                widthFactor: 1,
                child: Container(color: Colors.white.withValues(alpha: 0.35)),
              ),
            ),
          ),
          Icon(icon, color: Colors.white, size: 34),
        ],
      ),
    );
  }
}

/// สร้าง stream ครั้งเดียวต่อหน้าจอ (กันการ subscribe ใหม่ทุกครั้งที่ rebuild)
class _StreamsHolder extends StatefulWidget {
  final String washerId;
  final Widget Function(
    BuildContext context,
    Stream<DocumentSnapshot<Map<String, dynamic>>> washerStream,
    Stream<LiveSensorData> sensorStream,
  ) builder;

  const _StreamsHolder({required this.washerId, required this.builder});

  @override
  State<_StreamsHolder> createState() => _StreamsHolderState();
}

class _StreamsHolderState extends State<_StreamsHolder> {
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _washerStream = FirebaseFirestore.instance
      .collection(AppConstants.colWasher)
      .doc(widget.washerId)
      .snapshots();
  late final Stream<LiveSensorData> _sensorStream = SensorService.watch(widget.washerId);

  @override
  Widget build(BuildContext context) => widget.builder(context, _washerStream, _sensorStream);
}
