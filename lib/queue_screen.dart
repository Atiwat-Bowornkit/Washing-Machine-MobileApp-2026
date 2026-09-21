import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'app_provider.dart';
import 'constants.dart';

// UI ต้นแบบของระบบจองคิว — ข้อมูลคิว/ETA/ผ้าตกค้างยังเป็น mock รอผูกกับ
// Firestore collection QUEUE และ field Washer_clothes_detected (load cell) ภายหลัง
class QueueScreen extends StatefulWidget {
  final String washerId;
  final String dormitoryId;
  final String washerName;
  final String location;
  final int price;
  final Timestamp? currentFinishTime;
  final int queuePosition;
  final int queueTotal;
  final bool clothesDetected;

  const QueueScreen({
    super.key,
    required this.washerId,
    required this.dormitoryId,
    required this.washerName,
    required this.location,
    required this.price,
    this.currentFinishTime,
    this.queuePosition = 2,
    this.queueTotal = 4,
    this.clothesDetected = false,
  });

  @override
  State<QueueScreen> createState() => _QueueScreenState();
}

class _QueueScreenState extends State<QueueScreen> {
  Timer? _tickTimer;
  String _brand = '-';
  String _maxLoad = '-';
  int _durationMinutes = 30;

  @override
  void initState() {
    super.initState();
    _fetchWasherData();
    _tickTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchWasherData() async {
    try {
      DocumentSnapshot doc = await FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .doc(widget.washerId)
          .get();
      if (doc.exists && mounted) {
        var data = doc.data() as Map<String, dynamic>;
        var durationData = data['Washer_duration'] ?? 30;
        int durationMinutes = 30;
        if (durationData is num) {
          durationMinutes = durationData.toInt();
        } else if (durationData is String) {
          durationMinutes = int.tryParse(durationData) ?? 30;
        }
        setState(() {
          _brand = data['Washer_brand'] ?? '-';
          _maxLoad = data['Washer_maxload']?.toString() ?? '-';
          _durationMinutes = durationMinutes;
        });
      }
    } catch (e) {
      debugPrint('Error fetching washer data: $e');
    }
  }

  int get _estimatedMinutes {
    int minutesUntilCurrentDone = 0;
    if (widget.currentFinishTime != null) {
      minutesUntilCurrentDone = widget.currentFinishTime!.toDate().difference(DateTime.now()).inMinutes;
      if (minutesUntilCurrentDone < 0) minutesUntilCurrentDone = 0;
    }
    int aheadInQueue = widget.queuePosition - 1;
    return minutesUntilCurrentDone + (aheadInQueue * _durationMinutes);
  }

  bool get _isMyTurn => widget.queuePosition <= 1;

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
          appProvider.translate('คิวของฉัน', 'My Queue'),
          style: TextStyle(
            color: Theme.of(context).textTheme.bodyLarge?.color,
            fontSize: 18,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.5,
          ),
        ),
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: IconButton(
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: Colors.black.withOpacity(0.04), shape: BoxShape.circle),
              child: Icon(Icons.arrow_back_ios_new_rounded, color: Theme.of(context).iconTheme.color, size: 16),
            ),
            onPressed: () => Navigator.pop(context),
          ),
        ),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 20),
              _buildMachineInfo(appProvider),
              const SizedBox(height: 22),
              if (widget.clothesDetected) ...[
                _buildClothesWarning(appProvider),
                const SizedBox(height: 20),
              ],
              _buildQueueStatusCard(appProvider, isDark),
              const SizedBox(height: 24),
              _buildQueuePositionVisual(appProvider),
              const SizedBox(height: 28),
              _buildInfoNote(appProvider),
              const SizedBox(height: 36),
              _buildCancelButton(appProvider),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMachineInfo(AppProvider appProvider) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 20, offset: const Offset(0, 10)),
        ],
        border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.05)),
      ),
      child: Row(
        children: [
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.black.withOpacity(0.06), width: 1.5),
            ),
            child: const Icon(Icons.local_laundry_service_outlined, size: 65, color: Colors.black87),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.washerName,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, letterSpacing: -0.5),
                ),
                Text(
                  '$_brand · ${widget.location}',
                  style: TextStyle(fontSize: 15, color: Colors.grey.shade500, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _buildBadge('฿ ${widget.price}', AppConstants.primaryColor),
                    _buildBadge('$_maxLoad kg', Colors.blueGrey),
                    _buildBadge('$_durationMinutes min', Colors.orange),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color.withOpacity(0.8))),
    );
  }

  Widget _buildClothesWarning(AppProvider appProvider) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppConstants.warningColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppConstants.warningColor.withOpacity(0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_rounded, color: AppConstants.warningColor, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appProvider.translate('เครื่องว่างแล้วแต่ยังมีผ้าตกค้าง', 'Machine is free but clothes remain'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppConstants.warningColor),
                ),
                const SizedBox(height: 4),
                Text(
                  appProvider.translate(
                    'ระบบตรวจพบว่ายังมีผ้าอยู่ในเครื่อง (จาก Load Cell) คิวอาจล่าช้ากว่าที่ประเมินไว้',
                    'Load cell detected clothes still inside. Your wait may take longer than estimated.',
                  ),
                  style: TextStyle(fontSize: 12.5, color: Theme.of(context).textTheme.bodyMedium?.color, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQueueStatusCard(AppProvider appProvider, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: isDark ? Colors.blueGrey.withOpacity(0.1) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(32),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: _isMyTurn ? AppConstants.primaryColor : Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                if (!_isMyTurn) BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 2)),
              ],
            ),
            child: Text(
              _isMyTurn
                  ? appProvider.translate('ถึงคิวของคุณแล้ว', 'It\'s your turn')
                  : appProvider.translate('กำลังรอคิว', 'Waiting in queue'),
              style: TextStyle(
                color: _isMyTurn ? Colors.white : AppConstants.primaryColor,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                appProvider.translate('คิวที่ ', 'Position '),
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.blueGrey.shade600),
              ),
              Text(
                '${widget.queuePosition}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 40, height: 1, color: Color(0xFF00A9C0)),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  appProvider.translate(' จากทั้งหมด ${widget.queueTotal} คิว', ' of ${widget.queueTotal}'),
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.blueGrey.shade600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Divider(height: 1, thickness: 1, color: Theme.of(context).dividerColor.withOpacity(0.15)),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.timer_outlined, size: 18, color: Colors.blueGrey.shade600),
                  const SizedBox(width: 8),
                  Text(
                    appProvider.translate('เวลารอโดยประมาณ', 'Estimated wait'),
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.blueGrey.shade600),
                  ),
                ],
              ),
              Text(
                _isMyTurn
                    ? appProvider.translate('พร้อมเริ่มได้เลย', 'Ready now')
                    : appProvider.translate('~ $_estimatedMinutes นาที', '~ $_estimatedMinutes min'),
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Theme.of(context).textTheme.bodyLarge?.color),
              ),
            ],
          ),
          if (!_isMyTurn && widget.currentFinishTime != null) ...[
            const SizedBox(height: 6),
            Text(
              appProvider.translate(
                'เสร็จประมาณ ${DateFormat('HH:mm').format(DateTime.now().add(Duration(minutes: _estimatedMinutes)))}',
                'Around ${DateFormat('HH:mm').format(DateTime.now().add(Duration(minutes: _estimatedMinutes)))}',
              ),
              style: TextStyle(fontSize: 12.5, color: Colors.blueGrey.shade400, fontWeight: FontWeight.w600),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQueuePositionVisual(AppProvider appProvider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          appProvider.translate('ลำดับคิว', 'Queue order'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: -0.5),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 70,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: widget.queueTotal,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              int position = index + 1;
              bool isMe = position == widget.queuePosition;
              bool isPast = position < widget.queuePosition;
              Color bg = isMe
                  ? AppConstants.primaryColor
                  : (isPast ? AppConstants.successColor.withOpacity(0.15) : Colors.black.withOpacity(0.04));
              Color fg = isMe ? Colors.white : (isPast ? AppConstants.successColor : Colors.grey.shade500);

              return Column(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: bg,
                      shape: BoxShape.circle,
                      border: isMe ? Border.all(color: AppConstants.primaryColor, width: 2) : null,
                    ),
                    child: isPast
                        ? Icon(Icons.check_rounded, color: fg, size: 20)
                        : Text('$position', style: TextStyle(color: fg, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    isMe ? appProvider.translate('คุณ', 'You') : '',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppConstants.primaryColor),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildInfoNote(AppProvider appProvider) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.notifications_active_outlined, size: 18, color: Theme.of(context).hintColor),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            appProvider.translate(
              'เราจะแจ้งเตือนคุณอัตโนมัติเมื่อใกล้ถึงคิวของคุณ',
              'We\'ll notify you automatically when your turn is coming up.',
            ),
            style: TextStyle(fontSize: 13, color: Theme.of(context).hintColor, height: 1.4),
          ),
        ),
      ],
    );
  }

  Widget _buildCancelButton(AppProvider appProvider) {
    return SizedBox(
      width: double.infinity,
      height: 60,
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: AppConstants.errorColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        onPressed: () => _confirmCancel(appProvider),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.close_rounded, size: 18),
            const SizedBox(width: 8),
            Text(appProvider.translate('ยกเลิกคิว', 'Cancel Queue'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  void _confirmCancel(AppProvider appProvider) {
    showDialog(
      context: context,
      builder: (context) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          contentPadding: const EdgeInsets.all(25),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: AppConstants.errorColor.withOpacity(0.1), shape: BoxShape.circle),
                child: const Icon(Icons.remove_circle_outline_rounded, color: AppConstants.errorColor, size: 40),
              ),
              const SizedBox(height: 24),
              Text(
                appProvider.translate('ยกเลิกคิวนี้?', 'Cancel this queue?'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                appProvider.translate('คุณจะเสียตำแหน่งคิวปัจจุบันและต้องจองใหม่ภายหลัง', 'You will lose your current position and need to rejoin later.'),
                style: TextStyle(color: Theme.of(context).hintColor, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(appProvider.translate('ไม่ยกเลิก', 'Keep queue'), style: TextStyle(color: Theme.of(context).hintColor, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppConstants.errorColor,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        elevation: 0,
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.pop(context);
                      },
                      child: Text(appProvider.translate('ยกเลิกคิว', 'Cancel'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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
}
