import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'wash_screen.dart'; 
import 'navbar.dart';
import 'app_provider.dart';
import 'constants.dart';
import 'ui_kit.dart';
import 'animations.dart';
import 'package:flutter/services.dart';

enum HistoryFilter { all, wash, topup }

class HistoryScreen extends StatefulWidget {
  final HistoryFilter initialFilter;

  const HistoryScreen({super.key, this.initialFilter = HistoryFilter.all});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final User? currentUser = FirebaseAuth.instance.currentUser;
  late HistoryFilter _filter = widget.initialFilter;
  late final Stream<QuerySnapshot> _usageStream = FirebaseFirestore.instance
      .collection(AppConstants.colUsageHistory)
      .where('User_ID', isEqualTo: currentUser?.uid)
      .snapshots();
  late final Stream<QuerySnapshot> _topupStream = FirebaseFirestore.instance
      .collection(AppConstants.colTopupHistory)
      .where('User_ID', isEqualTo: currentUser?.uid)
      .where('Topup_status', isEqualTo: 'success')
      .snapshots();

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        automaticallyImplyLeading: false, 
        title: Text(appProvider.translate('ประวัติ', 'History')),
        centerTitle: true,
      ),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(25, 20, 25, 10),
                child: Text(
                  appProvider.translate('กำลังดำเนินการ', 'In Progress'), 
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: -0.5)
                ),
              ),
            ),
            _buildActiveWashersSection(appProvider),

            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
                child: Text(
                  appProvider.translate('ประวัติที่ผ่านมา', 'Past History'),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.2)
                ),
              ),
            ),
            SliverToBoxAdapter(child: _buildFilterBar(appProvider)),
            _buildPastHistory(appProvider),
          ],
        ),
      ),
      bottomNavigationBar: const CustomNavbar(selectedIndex: 2),
    );
  }

  Widget _buildActiveWashersSection(AppProvider appProvider) {
    return SliverToBoxAdapter(
      child: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection(AppConstants.colWasher)
            // กรองสถานะในแอป (Washer_status อาจเป็น 1 / "1" / "busy" ช่วงย้ายข้อมูล) — query ฟิลด์เดียว ไม่ต้องสร้าง index
            .where('Current_User_ID', isEqualTo: currentUser?.uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.symmetric(horizontal: 25),
              child: Shimmer(child: SkeletonBox(height: 120, radius: 28)),
            );
          }

          final busyDocs = (snapshot.data?.docs ?? const [])
              .where((d) => AppConstants.washerStatusOf((d.data() as Map<String, dynamic>?)?['Washer_status']) == AppConstants.washerBusy)
              .toList();
          if (busyDocs.isEmpty) {
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 25),
              padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor, 
                borderRadius: BorderRadius.circular(28), 
                border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.05))
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.local_laundry_service_outlined, 
                    color: Theme.of(context).dividerColor, 
                    size: 40
                  ),
                  const SizedBox(height: 12),
                  Text(
                    appProvider.translate('ไม่มีเครื่องซักผ้าที่กำลังทำงาน', 'No active machines'), 
                    style: TextStyle(
                      color: Theme.of(context).hintColor, 
                      fontWeight: FontWeight.w500
                    )
                  ),
                ],
              ),
            );
          }

          final activeMachines = busyDocs;

          return ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: activeMachines.length,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemBuilder: (context, index) {
              var data = activeMachines[index].data() as Map<String, dynamic>;
              String washerId = activeMachines[index].id;
              String dormId = data['Dormitory_ID'] ?? ''; 
              String washerName = data['Washer_name'] ?? 'Machine';
              String location = data['Washer_location'] ?? appProvider.translate('ไม่ระบุตำแหน่ง', 'Unknown location');
              String washerTypeId = (data['Washer_Type_ID'] as String?) ?? '';
              int price = int.tryParse(data['Washer_price']?.toString() ?? '40') ?? 40;
              Timestamp? finishTimestamp = data['Washer_finish_time'];
              var washerDuration = data['Washer_duration'] ?? 30;
              Timestamp? lastSeen = data['Washer_last_seen'];

              // 🚀 OFFLINE DETECTION
              bool isOffline = false;
              if (lastSeen != null) {
                final diff = DateTime.now().difference(lastSeen.toDate());
                if (diff.inMinutes >= AppConstants.offlineThresholdMinutes) {
                  isOffline = true;
                }
              }

              bool isDark = Theme.of(context).brightness == Brightness.dark;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InkWell(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => WashScreen(
                          washerId: washerId,
                          dormitoryId: dormId, 
                          washerName: washerName,
                          location: location,
                          price: price,
                          initialStatus: AppConstants.washerBusy,
                          initialFinishTime: finishTimestamp, 
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isOffline 
                          ? AppConstants.offlineColor 
                          : (isDark ? const Color(0xFF075985) : const Color(0xFF0EA5E9)), 
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: (isOffline 
                              ? AppConstants.offlineColor 
                              : (isDark ? Colors.black : const Color(0xFF0EA5E9))).withValues(alpha: isDark ? 0.4 : 0.3),
                          blurRadius: 12,
                          offset: const Offset(0, 6),
                        )
                      ],
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Stack(
                          children: [
                            _buildWasherIcon(),
                            if (isOffline)
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.cloud_off_rounded, size: 10, color: AppConstants.offlineColor),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: FutureBuilder<DocumentSnapshot>(
                                      future: FirebaseFirestore.instance.collection(AppConstants.colDormitory).doc(dormId).get(),
                                      builder: (context, dormSnap) {
                                        String displayDormName = appProvider.translate('กำลังโหลด...', 'Loading...');
                                        if (dormSnap.hasData && dormSnap.data!.exists) {
                                          var dormData = dormSnap.data!.data() as Map<String, dynamic>;
                                          displayDormName = dormData['Dromitory_name'] ?? dormData['Dormitory_name'] ?? appProvider.translate('ไม่ระบุหอพัก', 'Unknown Dorm');
                                        }
                                        return Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    displayDormName,
                                                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                if (isOffline)
                                                  Container(
                                                    margin: const EdgeInsets.only(left: 8),
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: Colors.white24,
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: Text(
                                                      appProvider.translate('ออฟไลน์', 'OFFLINE'),
                                                      style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              washerName,
                                              style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w500),
                                            ),
                                            const SizedBox(height: 6),
                                            Row(
                                              children: [
                                                const Icon(Icons.location_on, color: Colors.white60, size: 12),
                                                const SizedBox(width: 4),
                                                Expanded(
                                                  child: FutureBuilder<DocumentSnapshot?>(
                                                    future: washerTypeId.isNotEmpty
                                                        ? FirebaseFirestore.instance
                                                            .collection(AppConstants.colWasherType)
                                                            .doc(washerTypeId)
                                                            .get()
                                                        : Future<DocumentSnapshot?>.value(null),
                                                    builder: (context, typeSnap) {
                                                      String maxLoad = '10';
                                                      if (typeSnap.hasData && typeSnap.data?.exists == true) {
                                                        maxLoad = ((typeSnap.data!.data() as Map<String, dynamic>)['Capacity_kg'])?.toString() ?? '10';
                                                      }
                                                      return Text(
                                                        '$location • $maxLoad kg',
                                                        style: const TextStyle(color: Colors.white60, fontSize: 11),
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                      );
                                                    },
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        );
                                      }
                                    ),
                                  ),
                                  if (!isOffline)
                                    _buildTimerBadge(finishTimestamp, appProvider, washerId, washerName, data['Current_User_ID']),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (finishTimestamp != null && !isOffline)
                                LiveWashingProgress(
                                  finishTimestamp: finishTimestamp, 
                                  durationMinutes: washerDuration,
                                )
                              else
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: LinearProgressIndicator(
                                    value: isOffline ? 0.0 : 0.0,
                                    minHeight: 8,
                                    backgroundColor: Colors.white24,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ).animate(onPlay: (controller) => controller.repeat()).shimmer(duration: 2500.ms, color: Colors.white.withValues(alpha: 0.15)),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildWasherIcon() {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 45,
      height: 60,
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        children: [
          Container(
            height: 10,
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFCBD5E1),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
            ),
          ),
          Expanded(
            child: Center(
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark ? Colors.white.withValues(alpha: 0.2) : const Color(0xFFDBEAFE),
                  border: Border.all(color: isDark ? Colors.white38 : const Color(0xFF94A3B8), width: 2),
                ),
              ),
            ),
          ),
          Container(
            height: 10,
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.15) : const Color(0xFF94A3B8),
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(6)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimerBadge(Timestamp? finishTimestamp, AppProvider appProvider, String washerId, String washerName, String? userId) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: isDark ? Colors.white.withValues(alpha: 0.2) : const Color(0xFFE0F2FE),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.water_drop_outlined, color: isDark ? Colors.white : const Color(0xFF0284C7), size: 16),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white24),
          ),
          child: Row(
            children: [
              const Icon(Icons.hourglass_empty, color: Colors.white, size: 14),
              const SizedBox(width: 6),
              if (finishTimestamp != null)
                LiveCountdownText(
                  finishTimestamp: finishTimestamp,
                  appProvider: appProvider,
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                  washerId: washerId,
                  washerName: washerName,
                  userId: userId,
                )
              else
                const Text('00:00', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold, letterSpacing: 1)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFilterBar(AppProvider appProvider) {
    final filters = [
      (HistoryFilter.all, appProvider.translate('ทั้งหมด', 'All')),
      (HistoryFilter.wash, appProvider.translate('ซักผ้า', 'Washing')),
      (HistoryFilter.topup, appProvider.translate('เติมเงิน', 'Top-up')),
    ];

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
        border: Border.all(color: AppConstants.borderOf(context)),
      ),
      child: Row(
        children: [
          for (final (value, label) in filters)
            Expanded(
              child: GestureDetector(
                onTap: () {
                  if (_filter == value) return;
                  HapticFeedback.selectionClick();
                  setState(() => _filter = value);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: _filter == value ? AppConstants.primaryOf(context) : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: _filter == value ? Colors.white : Theme.of(context).hintColor,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPastHistory(AppProvider appProvider) {
    return StreamBuilder<QuerySnapshot>(
      stream: _usageStream,
      builder: (context, usageSnap) {
        return StreamBuilder<QuerySnapshot>(
          stream: _topupStream,
          builder: (context, topupSnap) {
            final waiting = usageSnap.connectionState == ConnectionState.waiting || topupSnap.connectionState == ConnectionState.waiting;
            if (waiting && !usageSnap.hasData && !topupSnap.hasData) {
              return const SliverSkeletonList(item: ListTileSkeleton(), count: 5, spacing: 8, padding: EdgeInsets.fromLTRB(20, 8, 20, 20));
            }

            // รวมประวัติซักผ้าและเติมเงินเป็นรายการเดียว เรียงจากใหม่ไปเก่า
            final entries = <_HistoryEntry>[
              if (_filter != HistoryFilter.topup)
                for (final doc in usageSnap.data?.docs ?? <QueryDocumentSnapshot>[])
                  _HistoryEntry.usage(doc),
              if (_filter != HistoryFilter.wash)
                for (final doc in topupSnap.data?.docs ?? <QueryDocumentSnapshot>[])
                  _HistoryEntry.topup(doc),
            ]..sort((a, b) {
                if (a.time == null || b.time == null) return 0;
                return b.time!.compareTo(a.time!);
              });

            if (entries.isEmpty) {
              final message = switch (_filter) {
                HistoryFilter.wash => appProvider.translate('คุณยังไม่มีประวัติการซักผ้า', 'No washing history yet'),
                HistoryFilter.topup => appProvider.translate('ยังไม่มีประวัติการเติมเงิน', 'No top-up history yet'),
                HistoryFilter.all => appProvider.translate('ยังไม่มีประวัติ', 'No history yet'),
              };
              return SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 40),
                  child: StateView(
                    icon: Icons.receipt_long_outlined,
                    title: message,
                    message: appProvider.translate(
                        'ประวัติจะแสดงที่นี่หลังจากคุณซักผ้าหรือเติมเงิน', 'Your washes and top-ups will appear here'),
                  ),
                ),
              );
            }

            // แทรกหัวข้อวันที่ระหว่างรายการ
            final children = <Widget>[];
            String? lastDay;
            for (final entry in entries) {
              final day = _dayLabel(entry.time?.toDate(), appProvider);
              if (day != lastDay) {
                children.add(_buildDayHeader(day));
                lastDay = day;
              }
              children.add(_buildHistoryTile(entry, appProvider));
            }

            return SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              sliver: SliverList(
                delegate: SliverChildListDelegate(
                  children
                      .asMap()
                      .entries
                      .map((e) => e.value.animate().fadeIn(duration: 300.ms, delay: (e.key.clamp(0, 10) * 30).ms))
                      .toList(),
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _dayLabel(DateTime? dt, AppProvider appProvider) {
    if (dt == null) return appProvider.translate('ไม่ระบุวันที่', 'Unknown date');
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return appProvider.translate('วันนี้', 'Today');
    if (diff == 1) return appProvider.translate('เมื่อวาน', 'Yesterday');
    return DateFormat('d MMM yyyy').format(dt);
  }

  Widget _buildDayHeader(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
      child: Text(
        label,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Theme.of(context).hintColor, letterSpacing: 0.2),
      ),
    );
  }

  Widget _buildHistoryTile(_HistoryEntry entry, AppProvider appProvider) {
    final isTopup = entry.isTopup;
    final color = isTopup ? AppConstants.successColor : AppConstants.primaryTextOf(context);
    final title = isTopup
        ? appProvider.translate('เติมเงิน', 'Top-up')
        : appProvider.translate('ซักผ้า', 'Washing');
    final subtitle = [
      if (entry.time != null) DateFormat('HH:mm').format(entry.time!.toDate()),
      if (isTopup) (entry.data['Topup_method'] ?? 'PromptPay').toString(),
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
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
            onTap: () => isTopup
                ? _showTopupDetail(context, entry.data, entry.id, appProvider)
                : _showHistoryDetail(context, entry.data, entry.id, appProvider),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                    child: Icon(
                      isTopup ? Icons.account_balance_wallet_outlined : Icons.local_laundry_service_outlined,
                      color: color,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                        if (subtitle.isNotEmpty)
                          Text(subtitle, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5)),
                      ],
                    ),
                  ),
                  Text(
                    '${isTopup ? '+' : '−'}฿${entry.amount}',
                    style: TextStyle(
                      color: isTopup ? AppConstants.successColor : Theme.of(context).textTheme.bodyLarge?.color,
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showTopupDetail(BuildContext context, Map<String, dynamic> data, String docId, AppProvider appProvider) {
    Timestamp? timestamp = data['created_at'];
    String fullDate = timestamp != null ? DateFormat('dd MMMM yyyy, HH:mm:ss').format(timestamp.toDate()) : '-';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + MediaQuery.of(context).padding.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36, height: 4,
              decoration: BoxDecoration(color: AppConstants.borderOf(context), borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 20),
            Text(appProvider.translate('รายละเอียดการเติมเงิน', 'Top-up Details'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(AppConstants.cardRadius),
                border: Border.all(color: AppConstants.borderOf(context)),
              ),
              child: Column(
                children: [
                  _buildDetailRow(appProvider.translate('สถานะ', 'Status'), appProvider.translate('สำเร็จ', 'Completed'), isSuccess: true, context: context),
                  const Divider(height: 28),
                  _buildDetailRow(appProvider.translate('ช่องทาง', 'Method'), (data['Topup_method'] ?? 'PromptPay').toString(), context: context),
                  const SizedBox(height: 12),
                  _buildDetailRow(appProvider.translate('เวลาที่ทำรายการ', 'Date/Time'), fullDate, context: context),
                  const SizedBox(height: 12),
                  _buildDetailRow(appProvider.translate('รหัสอ้างอิง', 'Reference'), (data['Reference_ID'] ?? docId).toString().toUpperCase(), isSmall: true, context: context),
                  const Divider(height: 28),
                  _buildDetailRow(appProvider.translate('ยอดเติม', 'Amount'), '฿${data['Topup_amount'] ?? 0}', isBold: true, color: AppConstants.successColor, context: context),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: Text(appProvider.translate('ปิด', 'Close')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showHistoryDetail(BuildContext context, Map<String, dynamic> data, String docId, AppProvider appProvider) {
    Timestamp? timestamp = data['created_at'];
    String washerId = data['Washer_ID'] ?? '';
    String fullDate = '';
    if (timestamp != null) {
      fullDate = DateFormat('dd MMMM yyyy, HH:mm:ss').format(timestamp.toDate());
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          // เผื่อแถบนำทางของระบบด้านล่าง ไม่ให้ปุ่ม "ปิด" ตกขอบ
          padding: EdgeInsets.fromLTRB(30, 30, 30, 30 + MediaQuery.paddingOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40, height: 4, 
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor.withValues(alpha: 0.2), 
                  borderRadius: BorderRadius.circular(2)
                )
              ),
              const SizedBox(height: 25),
              Text(appProvider.translate('รายละเอียดการใช้งาน', 'Usage Details'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, letterSpacing: -0.5)),
              const SizedBox(height: 30),
              
              // Ticket Look
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.1)),
                ),
                child: FutureBuilder<Map<String, String>>(
                  future: () async {
                    String wName = appProvider.translate('ไม่ระบุ', 'Unknown');
                    String dName = appProvider.translate('ไม่ระบุหอพัก', 'Unknown Dorm');
                    try {
                      var washerDoc = await FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(washerId).get();
                      if (washerDoc.exists) {
                        var wData = washerDoc.data() as Map<String, dynamic>;
                        wName = wData['Washer_name'] ?? wName;
                        String dormId = wData['Dormitory_ID'] ?? '';
                        if (dormId.isNotEmpty) {
                          var dormDoc = await FirebaseFirestore.instance.collection(AppConstants.colDormitory).doc(dormId).get();
                          if (dormDoc.exists) {
                            var dData = dormDoc.data() as Map<String, dynamic>;
                            dName = dData['Dromitory_name'] ?? dData['Dormitory_name'] ?? dName;
                          }
                        }
                      } else {
                        wName = appProvider.translate('ไม่พบข้อมูลเครื่อง', 'Machine not found');
                        dName = appProvider.translate('ไม่พบข้อมูลหอพัก', 'Dormitory not found');
                      }
                    } catch (e) {
                      // ignore
                    }
                    return {'washerName': wName, 'dormName': dName};
                  }(),
                  builder: (context, snapshot) {
                    String washerName = appProvider.translate('กำลังโหลด...', 'Loading...');
                    String location = appProvider.translate('กำลังโหลด...', 'Loading...');
                    
                    if (snapshot.hasData) {
                      washerName = snapshot.data!['washerName']!;
                      location = snapshot.data!['dormName']!;
                    }

                    return Column(
                      children: [
                        _buildDetailRow(appProvider.translate('สถานะ', 'Status'), appProvider.translate('สำเร็จ', 'Completed'), isSuccess: true, context: context),
                        const Divider(height: 30),
                        _buildDetailRow(appProvider.translate('เครื่องซักผ้า', 'Machine'), washerName, context: context),
                        const SizedBox(height: 15),
                        _buildDetailRow(appProvider.translate('หอพัก', 'Location'), location, context: context),
                        const SizedBox(height: 15),
                        _buildDetailRow(appProvider.translate('เวลาที่ทำรายการ', 'Date/Time'), fullDate, context: context),
                        const SizedBox(height: 15),
                        _buildDetailRow(appProvider.translate('รหัสอ้างอิง', 'Transaction ID'), docId.toUpperCase(), isSmall: true, context: context),
                        const Divider(height: 30),
                        _buildDetailRow(appProvider.translate('ยอดชำระ', 'Total Amount'), '฿${data['UsageHistory_price'] ?? 0}', isBold: true, color: AppConstants.primaryTextOf(context), context: context),
                      ],
                    );
                  }
                ),
              ),
              
              const SizedBox(height: 30),
              SizedBox(
                width: double.infinity,
                height: 60,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppConstants.primaryOf(context),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    elevation: 0,
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: Text(appProvider.translate('ปิด', 'Close'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {required BuildContext context, bool isSuccess = false, bool isBold = false, bool isSmall = false, Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label, 
          style: TextStyle(
            color: Theme.of(context).hintColor, 
            fontSize: 14, 
            fontWeight: FontWeight.w500
          )
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: isSmall ? 12 : 15,
              fontWeight: isBold || isSuccess ? FontWeight.bold : FontWeight.w600,
              color: isSuccess ? AppConstants.successColor : color ?? (isSmall ? Theme.of(context).hintColor : Theme.of(context).textTheme.bodyMedium?.color),
            ),
          ),
        ),
      ],
    );
  }
}

class LiveCountdownText extends StatefulWidget {
  final Timestamp finishTimestamp;
  final AppProvider appProvider;
  final TextStyle? style;
  final String? washerId;
  final String? washerName;
  final String? userId;

  const LiveCountdownText({
    super.key, 
    required this.finishTimestamp, 
    required this.appProvider, 
    this.style,
    this.washerId,
    this.washerName,
    this.userId,
  });

  @override
  State<LiveCountdownText> createState() => _LiveCountdownTextState();
}

class _LiveCountdownTextState extends State<LiveCountdownText> {
  Timer? _timer;
  String _displayTime = "00:00";

  @override
  void initState() {
    super.initState();
    _calculateTime();

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) _calculateTime();
    });
  }

  void _calculateTime() {
    Duration remaining = widget.finishTimestamp.toDate().difference(DateTime.now());

    if (remaining.isNegative) {
      String finishedText = widget.appProvider.translate("เสร็จสิ้นแล้ว", "Finished");
      if (_displayTime != finishedText) {
        if (mounted) setState(() => _displayTime = finishedText);
      }
      _timer?.cancel();
      // ไม่ต้องสั่งลบใน Database เพราะ Backend จัดการแล้ว
    } else {
      String newTime = "${remaining.inMinutes.toString().padLeft(2, '0')}:${(remaining.inSeconds % 60).toString().padLeft(2, '0')}";
      if (_displayTime != newTime && mounted) {
        setState(() => _displayTime = newTime);
      }
    }
  }
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _displayTime, 
      style: widget.style ?? const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 32, letterSpacing: -1),
    );
  }
}

class LiveWashingProgress extends StatefulWidget {
  final Timestamp finishTimestamp;
  final dynamic durationMinutes; 

  const LiveWashingProgress({super.key, required this.finishTimestamp, required this.durationMinutes});

  @override
  State<LiveWashingProgress> createState() => _LiveWashingProgressState();
}

class _LiveWashingProgressState extends State<LiveWashingProgress> {
  Timer? _timer;
  double _progress = 0.0;

  @override
  void initState() {
    super.initState();
    _calculateProgress();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (mounted) _calculateProgress();
    });
  }

  void _calculateProgress() {
    final now = DateTime.now();
    final finish = widget.finishTimestamp.toDate();
    
    final totalMillis = AppConstants.washDurationSeconds(widget.durationMinutes) * 1000;
    if (totalMillis <= 0) {
      if (mounted) setState(() => _progress = 1.0);
      return;
    }

    final remainingMillis = finish.difference(now).inMilliseconds;
    double newProgress = 1.0 - (remainingMillis / totalMillis).clamp(0.0, 1.0);
    
    if (mounted) setState(() => _progress = newProgress);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        height: 8,
        child: LinearProgressIndicator(
          value: _progress, 
          backgroundColor: Colors.white.withValues(alpha: 0.2),
          valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
        ),
      ),
    );
  }
}

class _HistoryEntry {
  final String id;
  final Map<String, dynamic> data;
  final bool isTopup;
  final Timestamp? time;
  final int amount;

  _HistoryEntry._(this.id, this.data, this.isTopup, this.time, this.amount);

  factory _HistoryEntry.usage(QueryDocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return _HistoryEntry._(doc.id, data, false, data['created_at'] as Timestamp?, _toInt(data['UsageHistory_price']));
  }

  factory _HistoryEntry.topup(QueryDocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return _HistoryEntry._(doc.id, data, true, data['created_at'] as Timestamp?, _toInt(data['Topup_amount']));
  }

  static int _toInt(dynamic v) => v is num ? v.toInt() : (int.tryParse(v?.toString() ?? '') ?? 0);
}
