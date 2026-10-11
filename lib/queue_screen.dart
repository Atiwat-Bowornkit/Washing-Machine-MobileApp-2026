import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'app_provider.dart';
import 'constants.dart';
import 'wash_screen.dart';

/// จองคิว / เช็คคิว ของเครื่องซักผ้าแต่ละเครื่อง
/// Firestore: WASHER/{id}/QUEUE/{doc}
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

  CollectionReference<Map<String, dynamic>> get _queueRef =>
      FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .doc(widget.washerId)
          .collection(AppConstants.colQueue);

  Stream<QuerySnapshot<Map<String, dynamic>>> get _queueStream =>
      _queueRef.where('Queue_status', isEqualTo: 'waiting').snapshots();

  Future<String> _fetchUserName(String uid) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection(AppConstants.colUser)
          .doc(uid)
          .get();
      if (doc.exists) {
        return (doc.data()?['User_name'] as String?) ?? 'User';
      }
    } catch (_) {}
    return FirebaseAuth.instance.currentUser?.displayName ?? 'User';
  }

  Future<void> _joinQueue(AppProvider appProvider) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _isJoining) return;

    setState(() => _isJoining = true);
    try {
      final existing = await _queueRef
          .where('User_ID', isEqualTo: user.uid)
          .where('Queue_status', isEqualTo: 'waiting')
          .limit(1)
          .get();

      if (existing.docs.isNotEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(appProvider.translate(
                  'คุณอยู่ในคิวเครื่องนี้อยู่แล้ว', 'You are already in this queue')),
              backgroundColor: AppConstants.warningColor,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            ),
          );
        }
        return;
      }

      final name = await _fetchUserName(user.uid);
      await _queueRef.add({
        'User_ID': user.uid,
        'User_name': name,
        'Queue_status': 'waiting',
        'Created_at': FieldValue.serverTimestamp(),
        'Washer_ID': widget.washerId,
        'Washer_name': widget.washerName,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(appProvider.translate(
                'จองคิวสำเร็จแล้ว', 'Successfully joined the queue')),
            backgroundColor: AppConstants.successColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(appProvider.translate(
                'จองคิวไม่สำเร็จ กรุณาลองใหม่', 'Could not join queue. Try again.')),
            backgroundColor: AppConstants.errorColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isJoining = false);
    }
  }

  Future<void> _leaveQueue(String docId, AppProvider appProvider) async {
    if (_isLeaving) return;
    setState(() => _isLeaving = true);
    try {
      await _queueRef.doc(docId).update({
        'Queue_status': 'cancelled',
        'Cancelled_at': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(appProvider.translate('ยกเลิกคิวแล้ว', 'Left the queue')),
            backgroundColor: AppConstants.offlineColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          ),
        );
      }
    } catch (e) {
      debugPrint('Leave queue error: $e');
    } finally {
      if (mounted) setState(() => _isLeaving = false);
    }
  }

  void _openWashScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => WashScreen(
          washerId: widget.washerId,
          dormitoryId: widget.dormitoryId,
          washerName: widget.washerName,
          location: widget.location,
          price: widget.price,
          initialStatus: 'ready',
          initialFinishTime: null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Text(
          appProvider.translate('คิวเครื่องซักผ้า', 'Machine Queue'),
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
              color: Colors.black.withOpacity(0.04),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.arrow_back_ios_new_rounded,
                size: 16, color: Theme.of(context).iconTheme.color),
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection(AppConstants.colWasher)
            .doc(widget.washerId)
            .snapshots(),
        builder: (context, washerSnap) {
          final washerData = washerSnap.data?.data() ?? {};
          final status = washerData['Washer_status']?.toString() ?? 'ready';
          final finishTime = washerData['Washer_finish_time'] as Timestamp?;
          final isBusy = status == 'busy' &&
              finishTime != null &&
              DateTime.now().isBefore(finishTime.toDate());
          final isMaintenance = status == 'maintenance';

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _queueStream,
            builder: (context, queueSnap) {
              if (queueSnap.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      appProvider.translate('โหลดคิวไม่สำเร็จ', 'Failed to load queue'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Theme.of(context).hintColor),
                    ),
                  ),
                );
              }

              final docs = List<QueryDocumentSnapshot<Map<String, dynamic>>>.from(
                  queueSnap.data?.docs ?? [])
                ..sort((a, b) {
                  final ta = a.data()['Created_at'] as Timestamp?;
                  final tb = b.data()['Created_at'] as Timestamp?;
                  if (ta == null && tb == null) return 0;
                  if (ta == null) return 1;
                  if (tb == null) return -1;
                  return ta.compareTo(tb);
                });
              QueryDocumentSnapshot<Map<String, dynamic>>? myEntry;
              int myPosition = -1;
              for (var i = 0; i < docs.length; i++) {
                if (docs[i].data()['User_ID'] == uid) {
                  myEntry = docs[i];
                  myPosition = i + 1;
                  break;
                }
              }
              final isMyTurn = myPosition == 1 && !isBusy && !isMaintenance;
              final etaMinutes = _estimateWaitMinutes(
                myPosition: myPosition > 0 ? myPosition : docs.length + 1,
                isBusy: isBusy,
                finishTime: finishTime,
                durationMinutes: widget.durationMinutes,
                inQueue: myPosition > 0,
              );

              return Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      physics: const BouncingScrollPhysics(),
                      children: [
                        _buildMachineHeader(appProvider, isBusy, isMaintenance, finishTime, isDark),
                        const SizedBox(height: 10),
                        if (myEntry != null)
                          _buildMyPositionCard(
                            appProvider,
                            myPosition,
                            docs.length,
                            etaMinutes,
                            isMyTurn,
                            isDark,
                          )
                        else
                          _buildJoinPromptCard(appProvider, docs.length, etaMinutes, isDark),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Text(
                              appProvider.translate('รายการคิว', 'Queue list'),
                              style: const TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.bold),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppConstants.primaryColor.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '${docs.length} ${appProvider.translate('คน', 'people')}',
                                style: const TextStyle(
                                  color: AppConstants.primaryColor,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (docs.isEmpty)
                          _buildEmptyQueue(appProvider, isDark)
                        else
                          ...List.generate(docs.length, (i) {
                            final data = docs[i].data();
                            final isMe = data['User_ID'] == uid;
                            return _buildQueueTile(
                              appProvider: appProvider,
                              position: i + 1,
                              name: data['User_name']?.toString() ?? 'User',
                              createdAt: data['Created_at'] as Timestamp?,
                              isMe: isMe,
                              isFirst: i == 0,
                              isDark: isDark,
                            );
                          }),
                      ],
                    ),
                  ),
                  _buildBottomBar(
                    appProvider: appProvider,
                    myEntry: myEntry,
                    isMyTurn: isMyTurn,
                    isMaintenance: isMaintenance,
                    isDark: isDark,
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  int _estimateWaitMinutes({
    required int myPosition,
    required bool isBusy,
    required Timestamp? finishTime,
    required int durationMinutes,
    required bool inQueue,
  }) {
    int peopleAhead = inQueue ? (myPosition - 1) : (myPosition - 1);
    if (peopleAhead < 0) peopleAhead = 0;

    int minutes = peopleAhead * durationMinutes;
    if (isBusy && finishTime != null) {
      final rem = finishTime.toDate().difference(DateTime.now()).inMinutes;
      minutes += rem.clamp(0, durationMinutes);
    } else if (!inQueue && isBusy) {
      // joining: current cycle + people already waiting
      if (finishTime != null) {
        final rem = finishTime.toDate().difference(DateTime.now()).inMinutes;
        minutes = rem.clamp(0, durationMinutes) + peopleAhead * durationMinutes;
      }
    }
    return minutes;
  }

  Widget _buildMachineHeader(
    AppProvider appProvider,
    bool isBusy,
    bool isMaintenance,
    Timestamp? finishTime,
    bool isDark,
  ) {
    Color statusColor = AppConstants.successColor;
    String statusText = appProvider.translate('ว่าง — พร้อมซัก', 'Available — Ready');
    IconData statusIcon = Icons.check_circle_rounded;

    if (isMaintenance) {
      statusColor = AppConstants.errorColor;
      statusText = appProvider.translate('ปิดปรับปรุง', 'Maintenance');
      statusIcon = Icons.build_circle_rounded;
    } else if (isBusy) {
      statusColor = AppConstants.warningColor;
      final end = finishTime != null
          ? DateFormat('HH:mm').format(finishTime.toDate())
          : '--:--';
      statusText = appProvider.translate('กำลังซัก · เสร็จประมาณ $end', 'In use · ends ~$end');
      statusIcon = Icons.hourglass_top_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.06)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: statusColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.local_laundry_service_rounded, color: statusColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.washerName,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(statusIcon, size: 12, color: statusColor),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        statusText,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMyPositionCard(
    AppProvider appProvider,
    int position,
    int total,
    int etaMinutes,
    bool isMyTurn,
    bool isDark,
  ) {
    final color = isMyTurn ? AppConstants.successColor : AppConstants.primaryColor;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Text(
              '#$position',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isMyTurn
                      ? appProvider.translate('ถึงคิวของคุณแล้ว!', "It's your turn!")
                      : appProvider.translate('คิวของคุณ · จาก $total คน', 'Your spot · of $total'),
                  style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  isMyTurn
                      ? appProvider.translate('พร้อมเริ่มซักได้เลย', 'You can start washing now')
                      : appProvider.translate(
                          'รอประมาณ $etaMinutes นาที', 'Est. wait ~$etaMinutes min'),
                  style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
                ),
              ],
            ),
          ),
          Icon(
            isMyTurn ? Icons.check_circle_rounded : Icons.schedule_rounded,
            color: color,
            size: 20,
          ),
        ],
      ),
    );
  }

  Widget _buildJoinPromptCard(
    AppProvider appProvider,
    int queueLength,
    int etaMinutes,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withOpacity(0.04) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppConstants.primaryColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.group_add_rounded,
                color: AppConstants.primaryColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  queueLength == 0
                      ? appProvider.translate('ยังไม่มีใครในคิว', 'Queue is empty')
                      : appProvider.translate(
                          'มี $queueLength คนรออยู่', '$queueLength people waiting'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  appProvider.translate(
                    'จองคิวเพื่อไม่พลาดเมื่อเครื่องว่าง',
                    'Join the queue so you do not miss your turn',
                  ),
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).hintColor,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyQueue(AppProvider appProvider, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.08)),
      ),
      child: Column(
        children: [
          Icon(Icons.inbox_outlined,
              size: 32, color: Theme.of(context).hintColor.withOpacity(0.4)),
          const SizedBox(height: 8),
          Text(
            appProvider.translate('คิวว่าง — เป็นคนแรกได้เลย', 'Empty — be the first'),
            style: TextStyle(
                color: Theme.of(context).hintColor,
                fontWeight: FontWeight.w600,
                fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _buildQueueTile({
    required AppProvider appProvider,
    required int position,
    required String name,
    required Timestamp? createdAt,
    required bool isMe,
    required bool isFirst,
    required bool isDark,
  }) {
    final timeStr = createdAt != null
        ? DateFormat('HH:mm').format(createdAt.toDate())
        : '--:--';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isMe
            ? AppConstants.primaryColor.withOpacity(isDark ? 0.18 : 0.08)
            : Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isMe
              ? AppConstants.primaryColor.withOpacity(0.35)
              : Theme.of(context).dividerColor.withOpacity(0.06),
          width: isMe ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isFirst
                  ? AppConstants.warningColor.withOpacity(0.15)
                  : (isDark ? Colors.white10 : Colors.grey.shade100),
              shape: BoxShape.circle,
            ),
            child: Text(
              '$position',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: isFirst ? AppConstants.warningColor : Theme.of(context).hintColor,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        isMe ? appProvider.translate('คุณ ($name)', 'You ($name)') : name,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isFirst) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppConstants.warningColor.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          appProvider.translate('คิวถัดไป', 'Next'),
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: AppConstants.warningColor,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  appProvider.translate('จองเมื่อ $timeStr', 'Joined at $timeStr'),
                  style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor),
                ),
              ],
            ),
          ),
          if (isFirst)
            const Icon(Icons.notifications_active_outlined,
                color: AppConstants.warningColor, size: 18),
        ],
      ),
    );
  }

  Widget _buildBottomBar({
    required AppProvider appProvider,
    required QueryDocumentSnapshot<Map<String, dynamic>>? myEntry,
    required bool isMyTurn,
    required bool isMaintenance,
    required bool isDark,
  }) {
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, MediaQuery.of(context).padding.bottom + 12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.3 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isMyTurn) ...[
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppConstants.successColor,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () async {
                  if (myEntry != null) {
                    await _queueRef.doc(myEntry.id).update({
                      'Queue_status': 'completed',
                      'Completed_at': FieldValue.serverTimestamp(),
                    });
                  }
                  if (mounted) _openWashScreen();
                },
                child: Text(
                  appProvider.translate('เริ่มซักผ้าเลย', 'Start washing now'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (myEntry == null)
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00EAFF),
                  foregroundColor: Colors.black87,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: isMaintenance || _isJoining
                    ? null
                    : () => _joinQueue(appProvider),
                child: _isJoining
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : Text(
                        appProvider.translate('จองคิวเครื่องนี้', 'Join this queue'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
              ),
            )
          else if (!isMyTurn)
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppConstants.errorColor,
                  side: BorderSide(color: AppConstants.errorColor.withOpacity(0.4)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _isLeaving
                    ? null
                    : () => _leaveQueue(myEntry.id, appProvider),
                child: _isLeaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : Text(
                        appProvider.translate('ยกเลิกคิว', 'Leave queue'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
              ),
            ),
        ],
      ),
    );
  }
}
