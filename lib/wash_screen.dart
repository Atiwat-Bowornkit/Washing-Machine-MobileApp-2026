import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'app_provider.dart';
import 'notification_service.dart';
import 'constants.dart';
import 'report_issue_screen.dart';
import 'topup_screen.dart';

class WashScreen extends StatefulWidget {
  final String washerId;
  final String dormitoryId;
  final String washerName;
  final String location;
  final int price;
  final String initialStatus;
  final Timestamp? initialFinishTime; 

  const WashScreen({
    super.key, 
    required this.washerId, 
    required this.dormitoryId,
    required this.washerName, 
    required this.location, 
    required this.price,
    required this.initialStatus,
    this.initialFinishTime,
  });

  @override
  State<WashScreen> createState() => _WashScreenState();
}

class _WashScreenState extends State<WashScreen> {
  bool _isWashing = false;
  Timer? _timer;
  
  int _totalSeconds = 1800; // Default 30 minutes
  int _remainingSeconds = 1800; 

  final User? currentUser = FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _fetchWasherDuration();
    if (widget.initialStatus == 'busy' && widget.initialFinishTime != null) {
      _startTicking(widget.initialFinishTime!.toDate());
    }
  }

  Future<void> _fetchWasherDuration() async {
    try {
      DocumentSnapshot doc = await FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .doc(widget.washerId)
          .get();
      
      if (doc.exists && mounted) {
        var data = doc.data() as Map<String, dynamic>;
        var durationData = data['Washer_duration'] ?? 30;
        
        // 🌟 แก้ไข: รองรับทั้ง int และ double จาก Firestore
        int durationMinutes = 30;
        if (durationData is num) {
          durationMinutes = durationData.toInt();
        } else if (durationData is String) {
          durationMinutes = int.tryParse(durationData) ?? (double.tryParse(durationData)?.toInt() ?? 30);
        }
        
        setState(() {
          _totalSeconds = durationMinutes * 60;
          // ถ้ายังไม่เริ่มซัก ให้โชว์เวลาเต็มตาม Duration จริง
          if (!_isWashing) {
            _remainingSeconds = _totalSeconds;
          }
        });
      }
    } catch (e) {
      debugPrint('Error fetching duration: $e');
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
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
      // 🌟 แก้ไข: ดึง Duration จริงมาใช้ก่อนเริ่ม Transaction
      DocumentSnapshot washerDoc = await FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .doc(widget.washerId)
          .get();
      
      int durationMinutes = 30;
      if (washerDoc.exists) {
        var durationData = (washerDoc.data() as Map<String, dynamic>)['Washer_duration'];
        if (durationData is num) {
          durationMinutes = durationData.toInt();
        } else if (durationData is String) {
          durationMinutes = int.tryParse(durationData) ?? (double.tryParse(durationData)?.toInt() ?? 30);
        }
      }

      DateTime finishTime = DateTime.now().add(Duration(minutes: durationMinutes)); 
      Timestamp finishTimestamp = Timestamp.fromDate(finishTime);

      DocumentReference userRef = FirebaseFirestore.instance.collection(AppConstants.colUser).doc(currentUser!.uid);
      DocumentReference washerRef = FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(widget.washerId);

      await FirebaseFirestore.instance.runTransaction((transaction) async {
        DocumentSnapshot userSnap = await transaction.get(userRef);
        var balanceData = (userSnap.data() as Map<String, dynamic>)['User_balance'] ?? 0;
        int currentBalance = (balanceData is num) ? balanceData.toInt() : (int.tryParse(balanceData.toString()) ?? 0);

        if (currentBalance < widget.price) throw Exception('เงินในวอลเล็ตไม่เพียงพอ');
        
        transaction.update(userRef, {'User_balance': currentBalance - widget.price});
        
        transaction.update(washerRef, {
          'Washer_status': 'busy',               
          'Washer_command': 1,                   
          'Washer_finish_time': finishTimestamp, 
          'Current_User_ID': currentUser!.uid, 
        });

        DocumentReference historyRef = FirebaseFirestore.instance.collection(AppConstants.colUsageHistory).doc();
        transaction.set(historyRef, {
          'User_ID': currentUser!.uid,
          'Washer_ID': widget.washerId,
          'UsageHistory_price': widget.price,
          'UsageHistory_timestamp': Timestamp.now(),
          'UsageHistory_duration': durationMinutes, // เก็บประวัติไว้ด้วยว่าซักกี่นาที
        });

        DocumentReference notifyRef = FirebaseFirestore.instance
            .collection(AppConstants.colUser)
            .doc(currentUser!.uid)
            .collection(AppConstants.colNotification)
            .doc();
        transaction.set(notifyRef, {
          'title': 'เริ่มการซักผ้า',
          'subtitle': 'เครื่อง ${widget.washerName} เริ่มทำงานแล้ว (฿${widget.price})',
          'timestamp': Timestamp.now(),
          'type': 'wash',
          'is_unread': true,
        });
      });

      setState(() {
        _totalSeconds = durationMinutes * 60;
      });
      _startTicking(finishTime);

      if (appProvider.notificationsEnabled) {
        await NotificationService().scheduleNotification(
          888, 
          appProvider.translate('ซักผ้าเสร็จแล้ว! 👕', 'Washing Finished! 👕'),       
          appProvider.translate(
            'เครื่อง ${widget.washerName} ทำงานเสร็จเรียบร้อยแล้ว อย่าลืมมารับผ้านะครับ',
            'Machine ${widget.washerName} has finished working. Don\'t forget to pick up your clothes.'
          ), 
          finishTime,               
        );
      }

    } catch (e) {
      if (mounted) {
        if (e.toString().contains('เงินในวอลเล็ตไม่เพียงพอ')) {
          _showInsufficientBalanceDialog(appProvider);
        } else {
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

  void _showInsufficientBalanceDialog(AppProvider appProvider) {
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
                decoration: BoxDecoration(
                  color: AppConstants.errorColor.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.account_balance_wallet_rounded, color: AppConstants.errorColor, size: 40),
              ),
              const SizedBox(height: 24),
              Text(
                appProvider.translate('ยอดเงินไม่เพียงพอ', 'Insufficient Balance'),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                appProvider.translate(
                  'เงินในวอลเล็ตของคุณไม่พอสำหรับการซักครั้งนี้ กรุณาเติมเงินก่อนทำรายการ', 
                  'Your wallet balance is not enough for this wash. Please top up before proceeding.'
                ),
                style: TextStyle(color: Theme.of(context).hintColor, fontSize: 15),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 30),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(
                        appProvider.translate('ไว้วันหลัง', 'Later'),
                        style: TextStyle(color: Theme.of(context).hintColor, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppConstants.primaryColor,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        elevation: 0,
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.push(context, MaterialPageRoute(builder: (context) => const TopupScreen()));
                      },
                      child: Text(
                        appProvider.translate('ไปเติมเงิน', 'Top-up Now'),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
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


  Future<void> _stopWashing() async {
    await FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(widget.washerId).update({
      'Washer_status': 'ready', 
      'Washer_command': 2, 
      'Washer_finish_time': FieldValue.delete(), 
      'Current_User_ID': FieldValue.delete(), 
    });

    if (currentUser != null) {
      await FirebaseFirestore.instance
          .collection(AppConstants.colUser)
          .doc(currentUser!.uid)
          .collection(AppConstants.colNotification)
          .add({
        'title': 'ซักผ้าเสร็จแล้ว! 👕',
        'subtitle': 'เครื่อง ${widget.washerName} ทำงานเสร็จสิ้นแล้ว อย่าลืมมารับผ้านะครับ',
        'timestamp': Timestamp.now(),
        'type': 'wash',
        'is_unread': true,
      });
    }
  }

  void _startTicking(DateTime finishAt) {
    _timer?.cancel();
    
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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: CircleAvatar(
            backgroundColor: Theme.of(context).cardColor.withOpacity(0.8),
            child: IconButton(
              icon: Icon(Icons.close_rounded, color: Theme.of(context).iconTheme.color, size: 20),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 15),
            child: TextButton.icon(
              icon: const Icon(Icons.report_problem_rounded, color: AppConstants.errorColor, size: 18),
              label: Text(
                appProvider.translate('รายงานปัญหา', 'Report'),
                style: const TextStyle(color: AppConstants.errorColor, fontWeight: FontWeight.bold),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => ReportIssueScreen(
                      washerId: widget.washerId,
                      washerName: widget.washerName,
                      dormitoryId: widget.dormitoryId,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      body: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppConstants.primaryColor.withOpacity(isDark ? 0.15 : 0.05),
              Theme.of(context).scaffoldBackgroundColor,
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 20),
              _buildTimerDisplay(),
              const SizedBox(height: 40),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 30),
                child: Column(
                  children: [
                    Text(
                      widget.washerName, 
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        letterSpacing: -1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.location_on_rounded, size: 16, color: Theme.of(context).hintColor),
                        const SizedBox(width: 4),
                        Text(
                          widget.location, 
                          style: TextStyle(
                            fontSize: 16, 
                            color: Theme.of(context).textTheme.bodyMedium?.color?.withOpacity(0.7)
                          )
                        ),
                      ],
                    ),
                    const SizedBox(height: 30),
                    _buildStatusBadge(appProvider),
                  ],
                ),
              ),
              const Spacer(),
              _buildActionButton(appProvider),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTimerDisplay() {
    double progress = _remainingSeconds / _totalSeconds;
    if (progress < 0) progress = 0;
    if (progress > 1) progress = 1;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color activeColor = AppConstants.primaryColor;
    Color glowColor = activeColor.withOpacity(isDark ? 0.4 : 0.3);

    return Center(
      child: Container(
        width: 300, height: 300,
        decoration: BoxDecoration(
          shape: BoxShape.circle, 
          color: Theme.of(context).cardColor,
          boxShadow: [
            BoxShadow(
              color: _isWashing 
                ? glowColor 
                : (isDark ? Colors.black.withOpacity(0.3) : Colors.black.withOpacity(0.05)),
              blurRadius: _isWashing ? 40 : 20, 
              spreadRadius: _isWashing ? 10 : 0,
            )
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 270, height: 270,
              child: CircularProgressIndicator(
                value: _isWashing ? progress : 1.0, 
                strokeWidth: 14,
                backgroundColor: Theme.of(context).dividerColor.withOpacity(isDark ? 0.15 : 0.05), 
                color: _isWashing ? activeColor : (isDark ? Colors.grey.shade700 : Colors.grey.shade300), 
                strokeCap: StrokeCap.round,
              ),
            ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _formatTime(_remainingSeconds),
                  style: TextStyle(
                    fontSize: 72, 
                    fontWeight: FontWeight.bold, 
                    color: _isWashing ? activeColor : (isDark ? Colors.grey.shade600 : Colors.grey.shade400), 
                    letterSpacing: -3
                  ),
                ),
                if (_isWashing) 
                  Text(
                    'เหลือเวลา', 
                    style: TextStyle(color: activeColor, fontWeight: FontWeight.bold, letterSpacing: 1, fontSize: 12)
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge(AppProvider appProvider) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          decoration: BoxDecoration(
            color: _isWashing 
                ? AppConstants.warningColor.withOpacity(0.1) 
                : AppConstants.successColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: (_isWashing ? AppConstants.warningColor : AppConstants.successColor).withOpacity(0.2)
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _isWashing ? Icons.sync_rounded : Icons.check_circle_rounded, 
                color: _isWashing ? AppConstants.warningColor : AppConstants.successColor, 
                size: 20
              ),
              const SizedBox(width: 10),
              Text(
                _isWashing 
                  ? appProvider.translate('เครื่องกำลังทำงาน', 'Washing in progress') 
                  : appProvider.translate('เครื่องว่าง พร้อมใช้งาน', 'Available for use'), 
                style: TextStyle(
                  color: _isWashing ? AppConstants.warningColor : AppConstants.successColor, 
                  fontWeight: FontWeight.bold,
                  fontSize: 15
                )
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton(AppProvider appProvider) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 30),
      child: Container(
        width: double.infinity, height: 70,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            if (!_isWashing)
              BoxShadow(
                color: AppConstants.primaryColor.withOpacity(0.3),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
          ],
        ),
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: _isWashing ? Theme.of(context).dividerColor.withOpacity(0.1) : AppConstants.primaryColor,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            elevation: 0,
          ),
          onPressed: _isWashing ? null : () => _showPaymentDialog(appProvider),
          child: Text(
            _isWashing 
              ? appProvider.translate('กำลังซัก...', 'Washing...') 
              : appProvider.translate('เริ่มซักผ้า (฿${widget.price})', 'Start Washing (฿${widget.price})'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, letterSpacing: -0.5),
          ),
        ),
      ),
    );
  }

  void _showPaymentDialog(AppProvider appProvider) {
    showDialog(
      context: context,
      builder: (context) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          title: Text(
            appProvider.translate('ยืนยันการซักผ้า', 'Confirm Washing'), 
            textAlign: TextAlign.center, 
            style: const TextStyle(fontWeight: FontWeight.bold)
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppConstants.primaryColor.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    _buildDetailRow(Icons.local_laundry_service_rounded, appProvider.translate('เครื่อง', 'Machine'), widget.washerName),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8.0),
                      child: Divider(height: 1, thickness: 0.5),
                    ),
                    _buildDetailRow(Icons.location_on_rounded, appProvider.translate('ตำแหน่ง', 'Location'), widget.location),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8.0),
                      child: Divider(height: 1, thickness: 0.5),
                    ),
                    _buildDetailRow(Icons.timer_rounded, appProvider.translate('เวลาซัก', 'Duration'), '${_totalSeconds ~/ 60} ${appProvider.translate('นาที', 'min')}'),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                '฿${widget.price}',
                style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: AppConstants.primaryColor),
              ),
              Text(
                appProvider.translate('ยอดที่ต้องชำระ', 'Total Payment'),
                style: TextStyle(color: Theme.of(context).hintColor, fontSize: 14),
              ),
            ],
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          actions: [
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context), 
                    child: Text(
                      appProvider.translate('ยกเลิก', 'Cancel'), 
                      style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)
                    )
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppConstants.primaryColor, 
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      elevation: 0,
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      _processPaymentAndStart();
                    },
                    child: Text(
                      appProvider.translate('ชำระเงิน', 'Pay Now'), 
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)
                    ),
                  ),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppConstants.primaryColor.withOpacity(0.7)),
        const SizedBox(width: 10),
        Text(label, style: const TextStyle(fontSize: 14, color: Colors.grey)),
        const Spacer(),
        Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
      ],
    );
  }
}
