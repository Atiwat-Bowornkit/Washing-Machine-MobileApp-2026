import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'wash_screen.dart'; 
import 'navbar.dart';
import 'app_provider.dart';
import 'constants.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final User? currentUser = FirebaseAuth.instance.currentUser;

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        automaticallyImplyLeading: false, 
        title: Text(
          appProvider.translate('ประวัติการใช้งาน', 'Usage History'), 
          style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: -0.5)
        ),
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
            SliverToBoxAdapter(child: _buildActiveWashers(appProvider)),

            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(25, 30, 25, 15),
                child: Text(
                  appProvider.translate('ประวัติที่ผ่านมา', 'Past History'), 
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: -0.5)
                ),
              ),
            ),
            _buildPastHistory(appProvider),
          ],
        ),
      ),
      bottomNavigationBar: const CustomNavbar(selectedIndex: 2),
    );
  }

  Widget _buildActiveWashers(AppProvider appProvider) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .where('Washer_status', isEqualTo: 'busy')
          .where('Current_User_ID', isEqualTo: currentUser?.uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 25),
            padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor, 
              borderRadius: BorderRadius.circular(28), 
              border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.05))
            ),
            child: Column(
              children: [
                Icon(Icons.local_laundry_service_outlined, color: Colors.grey.shade300, size: 40),
                const SizedBox(height: 12),
                Text(
                  appProvider.translate('ไม่มีเครื่องซักผ้าที่กำลังทำงาน', 'No active machines'), 
                  style: TextStyle(color: Colors.grey.shade500, fontWeight: FontWeight.w500)
                ),
              ],
            ),
          );
        }

        final activeMachines = snapshot.data!.docs;

        return SizedBox(
          height: 200, 
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: activeMachines.length,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemBuilder: (context, index) {
              var data = activeMachines[index].data() as Map<String, dynamic>;
              
              String washerId = activeMachines[index].id;
              String dormId = data['Dormitory_ID'] ?? ''; 
              String washerName = data['Washer_name'] ?? 'Machine';
              String location = data['Washer_location'] ?? appProvider.translate('ไม่ระบุตำแหน่ง', 'Unknown location');
              int price = int.tryParse(data['Washer_price']?.toString() ?? '40') ?? 40;
              
              Timestamp? finishTimestamp = data['Washer_finish_time'];

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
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
                          initialStatus: 'busy',
                          initialFinishTime: finishTimestamp, 
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(32),
                  child: Container(
                    width: 310,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppConstants.primaryColor, Color(0xFF0EA5E9)], 
                        begin: Alignment.topLeft, 
                        end: Alignment.bottomRight
                      ),
                      borderRadius: BorderRadius.circular(32),
                      boxShadow: [
                        BoxShadow(
                          color: AppConstants.primaryColor.withOpacity(0.4), 
                          blurRadius: 20, 
                          offset: const Offset(0, 10)
                        )
                      ],
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          right: -20, top: -20,
                          child: CircleAvatar(radius: 60, backgroundColor: Colors.white.withOpacity(0.08)),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.2),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white.withOpacity(0.3), width: 1),
                                ),
                                child: const Icon(Icons.sync_rounded, color: Colors.white, size: 36),
                              ),
                              const SizedBox(width: 20),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      washerName, 
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18, letterSpacing: -0.5)
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Icon(Icons.location_on_rounded, color: Colors.white.withOpacity(0.8), size: 12),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            location, 
                                            style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 12, fontWeight: FontWeight.w500),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withOpacity(0.1),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        appProvider.translate('กำลังทำงาน', 'In Progress'), 
                                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5)
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    if (finishTimestamp != null)
                                      LiveCountdownText(finishTimestamp: finishTimestamp, appProvider: appProvider)
                                    else
                                      const Text('00:00', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 32)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildPastHistory(AppProvider appProvider) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection(AppConstants.colUsageHistory)
          .where('User_ID', isEqualTo: currentUser?.uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const SliverToBoxAdapter(child: Center(child: CircularProgressIndicator()));
        
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.history_rounded, size: 64, color: Colors.grey.shade200),
                  const SizedBox(height: 16),
                  Text(
                    appProvider.translate('คุณยังไม่มีประวัติการซักผ้า', 'No washing history yet'), 
                    style: TextStyle(color: Colors.grey.shade400, fontWeight: FontWeight.w500)
                  ),
                ],
              ),
            ),
          );
        }

        var historyDocs = snapshot.data!.docs;
        historyDocs.sort((a, b) {
          var timeA = (a.data() as Map<String, dynamic>)['UsageHistory_timestamp'] as Timestamp?;
          var timeB = (b.data() as Map<String, dynamic>)['UsageHistory_timestamp'] as Timestamp?;
          if (timeA == null || timeB == null) return 0;
          return timeB.compareTo(timeA);
        });

        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 25.0),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                var doc = historyDocs[index];
                var data = doc.data() as Map<String, dynamic>;
                String washerName = data['Washer_name'] ?? appProvider.translate('เครื่องซักผ้า', 'Washing Machine');
                int price = data['UsageHistory_price'] ?? 0;
                Timestamp? timestamp = data['UsageHistory_timestamp'];
                
                String dateString = appProvider.translate('ไม่ระบุเวลา', 'Unknown time');
                if (timestamp != null) {
                  DateTime dt = timestamp.toDate();
                  dateString = DateFormat('dd MMM yyyy HH:mm').format(dt);
                }

                return Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.05)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.02), 
                        blurRadius: 10, 
                        offset: const Offset(0, 4)
                      )
                    ],
                  ),
                  child: InkWell(
                    onTap: () => _showHistoryDetail(context, data, doc.id, appProvider),
                    borderRadius: BorderRadius.circular(24),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppConstants.successColor.withOpacity(0.1), 
                              borderRadius: BorderRadius.circular(16)
                            ),
                            child: const Icon(Icons.check_circle_rounded, color: AppConstants.successColor),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  appProvider.translate('ซักผ้าสำเร็จ', 'Washing Successful'), 
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: -0.5)
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(Icons.calendar_today_rounded, size: 12, color: Colors.grey.shade400),
                                    const SizedBox(width: 4),
                                    Text(dateString, style: TextStyle(color: Colors.grey.shade500, fontSize: 13, fontWeight: FontWeight.w500)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '-฿$price', 
                            style: const TextStyle(color: AppConstants.errorColor, fontWeight: FontWeight.bold, fontSize: 18, letterSpacing: -0.5)
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
              childCount: historyDocs.length,
            ),
          ),
        );
      },
    );
  }

  void _showHistoryDetail(BuildContext context, Map<String, dynamic> data, String docId, AppProvider appProvider) {
    Timestamp? timestamp = data['UsageHistory_timestamp'];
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
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 25),
              Text(appProvider.translate('รายละเอียดการใช้งาน', 'Usage Details'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, letterSpacing: -0.5)),
              const SizedBox(height: 30),
              
              // Ticket Look
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.1)),
                ),
                child: FutureBuilder<DocumentSnapshot>(
                  future: FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(washerId).get(),
                  builder: (context, washerSnapshot) {
                    String washerName = appProvider.translate('กำลังโหลด...', 'Loading...');
                    String location = appProvider.translate('กำลังโหลด...', 'Loading...');
                    
                    if (washerSnapshot.hasData && washerSnapshot.data!.exists) {
                      var washerData = washerSnapshot.data!.data() as Map<String, dynamic>;
                      washerName = washerData['Washer_name'] ?? appProvider.translate('ไม่ระบุ', 'Unknown');
                      location = washerData['Washer_location'] ?? appProvider.translate('ไม่ระบุ', 'Unknown');
                    } else if (washerSnapshot.hasError || (washerSnapshot.connectionState == ConnectionState.done && !washerSnapshot.data!.exists)) {
                      washerName = appProvider.translate('ไม่พบข้อมูลเครื่อง', 'Machine not found');
                      location = appProvider.translate('ไม่พบข้อมูลหอพัก', 'Dormitory not found');
                    }

                    return Column(
                      children: [
                        _buildDetailRow(appProvider.translate('สถานะ', 'Status'), appProvider.translate('สำเร็จ', 'Completed'), isSuccess: true),
                        const Divider(height: 30),
                        _buildDetailRow(appProvider.translate('เครื่องซักผ้า', 'Machine'), washerName),
                        const SizedBox(height: 15),
                        _buildDetailRow(appProvider.translate('หอพัก', 'Location'), location),
                        const SizedBox(height: 15),
                        _buildDetailRow(appProvider.translate('เวลาที่ทำรายการ', 'Date/Time'), fullDate),
                        const SizedBox(height: 15),
                        _buildDetailRow(appProvider.translate('รหัสอ้างอิง', 'Transaction ID'), docId.toUpperCase(), isSmall: true),
                        const Divider(height: 30),
                        _buildDetailRow(appProvider.translate('ยอดชำระ', 'Total Amount'), '฿${data['UsageHistory_price'] ?? 0}', isBold: true, color: AppConstants.primaryColor),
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
                    backgroundColor: AppConstants.primaryColor,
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

  Widget _buildDetailRow(String label, String value, {bool isSuccess = false, bool isBold = false, bool isSmall = false, Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: Colors.grey.shade500, fontSize: 14, fontWeight: FontWeight.w500)),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: isSmall ? 12 : 15,
              fontWeight: isBold || isSuccess ? FontWeight.bold : FontWeight.w600,
              color: isSuccess ? AppConstants.successColor : color ?? (isSmall ? Colors.grey : null),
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

  const LiveCountdownText({super.key, required this.finishTimestamp, required this.appProvider});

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
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 32, letterSpacing: -1),
    );
  }
}
