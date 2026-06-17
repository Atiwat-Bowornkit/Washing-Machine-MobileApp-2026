import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'home_screens.dart';
import 'report_issue_screen.dart';
import 'topup_screen.dart';
import 'app_provider.dart';
import 'notification_service.dart';
import 'constants.dart';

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
  bool _isStarting = false;
  int _startCountdown = 5;
  Timer? _timer;
  Timer? _startTimer;
  
  int _totalSeconds = 1800; // Default 30 minutes
  int _remainingSeconds = 1800; 
  String _brand = '-';
  String _maxLoad = '-';
  String _dormName = '';

  final User? currentUser = FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _dormName = widget.location; // Fallback
    _fetchWasherData();
    _fetchDormitoryName();
    if (widget.initialStatus == 'busy' && widget.initialFinishTime != null) {
      _startTicking(widget.initialFinishTime!.toDate());
    }
  }

  Future<void> _fetchDormitoryName() async {
    try {
      DocumentSnapshot dormDoc = await FirebaseFirestore.instance
          .collection(AppConstants.colDormitory)
          .doc(widget.dormitoryId)
          .get();
      if (dormDoc.exists && mounted) {
        setState(() {
          _dormName = (dormDoc.data() as Map<String, dynamic>)['Dormitory_name'] ?? widget.location;
        });
      }
    } catch (e) {
      debugPrint('Error fetching dorm name: $e');
    }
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
          durationMinutes = int.tryParse(durationData) ?? (double.tryParse(durationData)?.toInt() ?? 30);
        }
        
        setState(() {
          _totalSeconds = durationMinutes * 60;
          _brand = data['Washer_brand'] ?? 'LG Smart ThinQ';
          _maxLoad = data['Washer_maxload']?.toString() ?? '10.5';
          
          if (!_isWashing) {
            _remainingSeconds = _totalSeconds;
          }
        });
      }
    } catch (e) {
      debugPrint('Error fetching washer data: $e');
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _startTimer?.cancel();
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
      DocumentSnapshot washerDoc = await FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .doc(widget.washerId)
          .get();
      
      if (washerDoc.exists) {
        var data = washerDoc.data() as Map<String, dynamic>;
        
        // 🚀 MAINTENANCE CHECK
        if (data['Washer_status'] == 'maintenance') {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(appProvider.translate('เครื่องนี้กำลังปิดปรับปรุง ไม่สามารถเริ่มทำงานได้', 'Machine is under maintenance, cannot start')),
                backgroundColor: AppConstants.errorColor,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              )
            );
          }
          return;
        }

        // 🚀 OFFLINE DETECTION
        Timestamp? lastSeen = data['Washer_last_seen'];
        if (lastSeen != null) {
          final diff = DateTime.now().difference(lastSeen.toDate());
          if (diff.inMinutes >= AppConstants.offlineThresholdMinutes) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(appProvider.translate('เครื่องนี้ขาดการเชื่อมต่อ ไม่สามารถเริ่มทำงานได้', 'Machine is offline, cannot start')),
                  backgroundColor: AppConstants.offlineColor,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                )
              );
            }
            return;
          }
        }
      }

      int durationMinutes = 30;
      if (washerDoc.exists) {
        var durationData = (washerDoc.data() as Map<String, dynamic>)['Washer_duration'];
        if (durationData is num) {
          durationMinutes = durationData.toInt();
        } else if (durationData is String) {
          durationMinutes = int.tryParse(durationData) ?? (double.tryParse(durationData)?.toInt() ?? 30);
        }
      }

      // Add a 5-second starting delay so the countdown begins after the machine actually starts
      DateTime finishTime = DateTime.now().add(Duration(minutes: durationMinutes)).add(const Duration(seconds: 5)); 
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
          'Washer_name': widget.washerName,
          'UsageHistory_price': widget.price,
          'UsageHistory_timestamp': Timestamp.now(),
          'UsageHistory_duration': durationMinutes,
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
        _isStarting = true;
        _startCountdown = 5;
      });

      _startTimer?.cancel();
      _startTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() {
          _startCountdown--;
          if (_startCountdown <= 0) {
            timer.cancel();
            _isStarting = false;
            
            _totalSeconds = durationMinutes * 60;
            _startTicking(finishTime);
          }
        });
      });

      if (!mounted) return;
      if (appProvider.notificationsEnabled) {
        await NotificationService().scheduleNotification(
          888, 
          appProvider.translate('ซักผ้าเสร็จแล้ว!', 'Washing Finished!'),       
          appProvider.translate(
            'เครื่อง ${widget.washerName} ทำงานเสร็จเรียบร้อยแล้ว อย่าลืมมารับผ้านะครับ',
            'Machine ${widget.washerName} has finished working. Don\'t forget to pick up your clothes.'
          ), 
          finishTime,               
        );
      }

    } catch (e) {
      if (e.toString().contains('เงินในวอลเล็ตไม่เพียงพอ')) {
        if (mounted) {
          _showInsufficientBalanceDialog(appProvider);
        }
      } else {
        if (mounted) {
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
        'title': 'ซักผ้าเสร็จแล้ว!',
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
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Text(
          _dormName.isNotEmpty ? _dormName : widget.location,
          style: TextStyle(
            color: Theme.of(context).textTheme.bodyLarge?.color,
            fontSize: 18,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.5,
          ),
        ),
        leading: _isStarting 
            ? null // Hide back button during starting delay
            : Padding(
                padding: const EdgeInsets.only(left: 12),
                child: IconButton(
                  icon: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.04), 
                      shape: BoxShape.circle
                    ),
                    child: Icon(Icons.arrow_back_ios_new_rounded, color: Theme.of(context).iconTheme.color, size: 16),
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
      ),
      body: _isStarting 
          ? _buildStartingOverlay(appProvider)
          : SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 20),
                    // Machine Info Section
                    _buildMachineInfo(appProvider),
                    const SizedBox(height: 25),
                    // Status Card with Linear Progress Bar
                    _buildStatusCard(appProvider),
                    const SizedBox(height: 30),
                    // Summary Section
                    _buildSummarySection(appProvider),
                    const SizedBox(height: 35),
                    // Action Buttons
                    _buildActionButtons(appProvider),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildStartingOverlay(AppProvider appProvider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 30),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(height: 60),
          // Clean premium loader
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 160,
                height: 160,
                child: CircularProgressIndicator(
                  value: (5 - _startCountdown) / 5,
                  strokeWidth: 8,
                  backgroundColor: isDark ? Colors.white12 : Colors.black.withOpacity(0.04),
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF00EAFF)),
                ),
              ),
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white10 : Colors.grey.shade50,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.black.withOpacity(0.04), width: 1.5),
                  boxShadow: isDark ? [] : [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 15,
                      offset: const Offset(0, 5),
                    )
                  ],
                ),
                child: Center(
                  child: Text(
                    '$_startCountdown',
                    style: const TextStyle(
                      fontSize: 48,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF00EAFF),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 50),
          Text(
            appProvider.translate('กำลังเตรียมการทำงาน...', 'Preparing Machine...'),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 15),
          Text(
            appProvider.translate(
              'ระบบกำลังส่งคำสั่งเริ่มทำงานไปยังเครื่องซักผ้า กรุณารอสักครู่',
              'The system is sending the start command to the washing machine. Please wait.'
            ),
            style: TextStyle(
              fontSize: 15,
              color: isDark ? Colors.white60 : Colors.grey.shade600,
              height: 1.5,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 80),
        ],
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
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 20,
            offset: const Offset(0, 10),
          )
        ],
        border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.05)),
      ),
      child: Row(
        children: [
          // Washer Illustration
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
                  _brand,
                  style: TextStyle(fontSize: 15, color: Colors.grey.shade500, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _buildBadge('฿ ${widget.price}', AppConstants.primaryColor),
                    _buildBadge('$_maxLoad kg', Colors.blueGrey),
                    _buildBadge('${_totalSeconds ~/ 60} min', Colors.orange),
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
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color.withOpacity(0.8)),
      ),
    );
  }

  Widget _buildStatusCard(AppProvider appProvider) {
    double progress = _isWashing ? (1 - (_remainingSeconds / _totalSeconds)) : 0.0;
    if (progress < 0) progress = 0;
    if (progress > 1) progress = 1;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark 
          ? Colors.blueGrey.withOpacity(0.1) 
          : const Color(0xFFF1F5F9), 
        borderRadius: BorderRadius.circular(32),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: _isWashing ? AppConstants.primaryColor : Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                if (!_isWashing) BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 2))
              ]
            ),
            child: Text(
              _isWashing ? appProvider.translate('กำลังทำงาน', 'In Progress') : appProvider.translate('พร้อมใช้งาน', 'Ready'),
              style: TextStyle(
                color: _isWashing ? Colors.white : AppConstants.primaryColor, 
                fontSize: 12, 
                fontWeight: FontWeight.bold
              ),
            ),
          ),
          const SizedBox(height: 25),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                appProvider.translate('เวลาคงเหลือ', 'Remaining time'),
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.blueGrey.shade600),
              ),
              Text(
                _isWashing ? _formatTime(_remainingSeconds) : '${_totalSeconds ~/ 60}:00',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22, color: Theme.of(context).textTheme.bodyLarge?.color),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 12,
              backgroundColor: Colors.black.withOpacity(0.05),
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF00EAFF)),
            ),
          ),
          if (_isWashing) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  appProvider.translate(
                    'เสร็จประมาณ ${DateFormat('HH:mm').format(DateTime.now().add(Duration(seconds: _remainingSeconds)))}', 
                    'Ends at ${DateFormat('HH:mm').format(DateTime.now().add(Duration(seconds: _remainingSeconds)))}'
                  ),
                  style: TextStyle(fontSize: 13, color: Colors.blueGrey.shade700, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ]
        ],
      ),
    );
  }

  Widget _buildSummarySection(AppProvider appProvider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          appProvider.translate('สรุปรายการ', 'Summary'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: -0.5),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(appProvider.translate('บริการเครื่องซักผ้า', 'Washing Service'), style: TextStyle(fontSize: 16, color: Theme.of(context).textTheme.bodyMedium?.color)),
            Text('฿ ${widget.price}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '$_brand · $_maxLoad kg',
          style: TextStyle(color: Colors.grey.shade500, fontSize: 14, fontWeight: FontWeight.w500),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Divider(height: 1, thickness: 1.2, color: Theme.of(context).dividerColor.withOpacity(0.1)),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(appProvider.translate('รวมทั้งสิ้น', 'Grand Total'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Text(
              '฿ ${widget.price}', 
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppConstants.primaryColor)
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActionButtons(AppProvider appProvider) {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          height: 65,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF00EAFF).withOpacity(0.3),
                  blurRadius: 15,
                  offset: const Offset(0, 8),
                )
              ],
            ),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00EAFF),
                foregroundColor: Colors.black87,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                elevation: 0,
              ),
              onPressed: _isWashing
                  ? () => Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (context) => const HomeScreen()), (route) => false)
                  : () async {
                      // 🚀 Fetch fresh status before showing dialog
                      try {
                        DocumentSnapshot doc = await FirebaseFirestore.instance
                            .collection(AppConstants.colWasher)
                            .doc(widget.washerId)
                            .get();
                        if (doc.exists) {
                          var data = doc.data() as Map<String, dynamic>;

                          // 🚀 Check maintenance
                          if (data['Washer_status'] == 'maintenance') {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(appProvider.translate('เครื่องนี้กำลังปิดปรับปรุง', 'This machine is under maintenance')),
                                  backgroundColor: AppConstants.errorColor,
                                  behavior: SnackBarBehavior.floating,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                                )
                              );
                            }
                            return;
                          }

                          // 🚀 Check offline
                          Timestamp? lastSeen = data['Washer_last_seen'];
                          if (lastSeen != null) {
                            final diff = DateTime.now().difference(lastSeen.toDate());
                            if (diff.inMinutes >= AppConstants.offlineThresholdMinutes) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(appProvider.translate('เครื่องนี้ขาดการเชื่อมต่อ (Offline)', 'This machine is offline')),
                                    backgroundColor: AppConstants.offlineColor,
                                    behavior: SnackBarBehavior.floating,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                                  )
                                );
                              }
                              return;
                            }
                          }
                        }
                      } catch (e) {
                        debugPrint('Error checking machine status: $e');
                      }
                      if (mounted) {
                        _showPaymentDialog(appProvider);
                      }
                    },
              child: Text(
                _isWashing 
                    ? appProvider.translate('กลับไปยังหน้าแรก', 'Return to Home') 
                    : appProvider.translate('เริ่มซักผ้า (฿${widget.price})', 'Start Washing (฿${widget.price})'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          height: 60,
          child: TextButton(
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFEF4444),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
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
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.report_problem_rounded, size: 18),
                const SizedBox(width: 8),
                Text(
                  appProvider.translate('รายงานปัญหา', 'Report Problem'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _showPaymentDialog(AppProvider appProvider) {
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
              Text(
                appProvider.translate('ยืนยันการซักผ้า', 'Confirm Washing'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.grey.shade50,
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
