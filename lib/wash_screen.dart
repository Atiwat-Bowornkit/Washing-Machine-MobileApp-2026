import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart'; // 🌟 เพิ่ม import
import 'app_provider.dart'; // 🌟 เพิ่ม import
import 'notification_service.dart';
import 'constants.dart';
import 'report_issue_screen.dart'; // 🌟 นำเข้าหน้าแจ้งปัญหา

class WashScreen extends StatefulWidget {
  final String washerId;
  final String dormitoryId; // 🌟 เพิ่ม Dormitory ID
  final String washerName;
  final String location;
  final int price;
  final String initialStatus;
  final Timestamp? initialFinishTime; 

  const WashScreen({
    super.key, 
    required this.washerId, 
    required this.dormitoryId, // 🌟 เพิ่ม Dormitory ID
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
  
  // 🌟 1. กำหนดเวลาเป็น 20 วินาที
  final int _totalSeconds = 20; 
  int _remainingSeconds = 20; 

  final User? currentUser = FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    if (widget.initialStatus == 'busy' && widget.initialFinishTime != null) {
      _startTicking(widget.initialFinishTime!.toDate());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // 🌟 2. แก้สมการแปลงเวลาให้ถูกต้อง (หาร 60 หา นาที, เศษ 60 หา วินาที)
  String _formatTime(int seconds) {
    if (seconds <= 0) return "00:00";
    int minutes = seconds ~/ 60; 
    int secs = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  Future<void> _processPaymentAndStart() async {
    if (currentUser == null) return;
    try {
      // 🌟 แก้จาก 10 เป็น 20 วินาที
      DateTime finishTime = DateTime.now().add(const Duration(seconds: 20)); 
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
        });

        // 🌟 บันทึกการแจ้งเตือนลง Firestore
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

      // ถ้าจ่ายเงินสำเร็จ ให้เวลาเริ่มเดิน
      _startTicking(finishTime);

      print("✅ จ่ายเงินสำเร็จ กำลังสั่งตั้งเวลาแจ้งเตือน...");

      // 🌟 ตรวจสอบการตั้งค่าแจ้งเตือน
      final appProvider = Provider.of<AppProvider>(context, listen: false);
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
        print("✅ ตั้งเวลาแจ้งเตือนสำเร็จแล้ว!");
      } else {
        print("🔕 ข้ามการแจ้งเตือนเนื่องจากผู้ใช้ปิดไว้ในตั้งค่า");
      }

    } catch (e) {
      print("🚨🚨🚨 ERROR แจ้งเตือนล้มเหลว: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('ข้อผิดพลาด: $e'), 
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 4),
          )
        );
      }
    }
  }


  Future<void> _stopWashing() async {
    // 1. อัปเดตสถานะเครื่องใน WASHER
    await FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(widget.washerId).update({
      'Washer_status': 'ready', 
      'Washer_command': 2, 
      'Washer_finish_time': FieldValue.delete(), 
      'Current_User_ID': FieldValue.delete(), 
    });

    // 2. เพิ่มการแจ้งเตือนลงในหน้า Notification List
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
      
      // คำนวณเวลาที่เหลือ ณ วินาทีแรก
      int secondsLeft = finishAt.difference(DateTime.now()).inSeconds;
      
      // 🌟 แก้ Logic ให้รองรับ 20 วินาที
      if (secondsLeft >= 18 && secondsLeft <= 20) {
        _remainingSeconds = 20;
      } else {
        _remainingSeconds = secondsLeft;
      }
    });
    
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        _remainingSeconds--; 
        
        if (_remainingSeconds <= 0) {
          _isWashing = false;
          timer.cancel();
          _stopWashing(); 
        }
      });
    });
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.close, color: Colors.black87), onPressed: () => Navigator.pop(context)),
        title: const Text('เครื่องซักผ้า', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.report_problem_outlined, color: Colors.redAccent, size: 18),
            label: const Text('รายงานปัญหา', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 13)),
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
          const SizedBox(width: 10),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 30),
            _buildTimerDisplay(),
            const SizedBox(height: 40),
            Text(widget.washerName, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.black87)),
            const SizedBox(height: 8),
            Text(widget.location, style: const TextStyle(fontSize: 16, color: Colors.grey)),
            const SizedBox(height: 20),
            _buildStatusBadge(),
            const Spacer(),
            _buildActionButton(),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildTimerDisplay() {
    double progress = _remainingSeconds / _totalSeconds;
    if (progress < 0) progress = 0;
    if (progress > 1) progress = 1;

    return Center(
      child: Container(
        width: 280, height: 280,
        decoration: BoxDecoration(
          shape: BoxShape.circle, color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: _isWashing ? Colors.blueAccent.withOpacity(0.3) : Colors.black.withOpacity(0.05),
              blurRadius: _isWashing ? 40 : 20, spreadRadius: _isWashing ? 10 : 0,
            )
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 250, height: 250,
              child: CircularProgressIndicator(
                value: _isWashing ? progress : 1.0, strokeWidth: 12,
                backgroundColor: Colors.grey.shade100, color: _isWashing ? Colors.blueAccent : Colors.grey.shade300, strokeCap: StrokeCap.round,
              ),
            ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _formatTime(_remainingSeconds),
                  style: TextStyle(fontSize: 64, fontWeight: FontWeight.bold, color: _isWashing ? Colors.blueAccent.shade700 : Colors.grey.shade400, letterSpacing: -2),
                ),
                if (_isWashing) const Text('เหลือเวลา', style: TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(color: _isWashing ? Colors.orange.shade50 : Colors.green.shade50, borderRadius: BorderRadius.circular(30)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_isWashing ? Icons.sync : Icons.check_circle, color: _isWashing ? Colors.orange : Colors.green, size: 20),
          const SizedBox(width: 8),
          Text(_isWashing ? 'เครื่องกำลังทำงาน' : 'เครื่องว่าง พร้อมใช้งาน', style: TextStyle(color: _isWashing ? Colors.orange : Colors.green, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildActionButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 30),
      child: SizedBox(
        width: double.infinity, height: 65,
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: _isWashing ? Colors.grey.shade300 : Colors.blueAccent.shade700,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            elevation: _isWashing ? 0 : 10, shadowColor: Colors.blueAccent.withOpacity(0.5),
          ),
          onPressed: _isWashing ? null : () {
            showDialog(
              context: context,
              builder: (context) => AlertDialog(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                title: const Text('ชำระเงิน', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold)),
                content: Text('เริ่มซักผ้าในราคา ${widget.price} บาท?', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
                actionsAlignment: MainAxisAlignment.spaceEvenly,
                actions: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey))),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.blueAccent.shade700, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
                    onPressed: () {
                      Navigator.pop(context);
                      _processPaymentAndStart();
                    },
                    child: const Text('ยืนยัน', style: TextStyle(color: Colors.white)),
                  )
                ],
              ),
            );
          },
          child: Text(
            _isWashing ? 'กำลังซัก...' : 'เริ่มซักผ้า (฿${widget.price})',
            style: TextStyle(color: _isWashing ? Colors.grey.shade600 : Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }
}
