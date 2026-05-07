import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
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
                padding: const EdgeInsets.fromLTRB(25, 20, 25, 15),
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
          height: 160, 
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
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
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
                  borderRadius: BorderRadius.circular(28),
                  child: Container(
                    width: 300,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppConstants.primaryColor, AppConstants.accentColor], 
                        begin: Alignment.topLeft, 
                        end: Alignment.bottomRight
                      ),
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: [
                        BoxShadow(
                          color: AppConstants.primaryColor.withOpacity(0.3), 
                          blurRadius: 15, 
                          offset: const Offset(0, 8)
                        )
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), shape: BoxShape.circle),
                          child: const Icon(Icons.sync_rounded, color: Colors.white, size: 32),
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
                              Text(
                                appProvider.translate('กำลังทำงาน • เหลือเวลา', 'In progress • Time left'), 
                                style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12, fontWeight: FontWeight.w500)
                              ),
                              const SizedBox(height: 2),
                              if (finishTimestamp != null)
                                LiveCountdownText(finishTimestamp: finishTimestamp, appProvider: appProvider)
                              else
                                const Text('00:00', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 28)),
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
                var data = historyDocs[index].data() as Map<String, dynamic>;
                String washerName = data['Washer_name'] ?? appProvider.translate('เครื่องซักผ้า', 'Washing Machine');
                int price = data['UsageHistory_price'] ?? 0;
                Timestamp? timestamp = data['UsageHistory_timestamp'];
                
                String dateString = appProvider.translate('ไม่ระบุเวลา', 'Unknown time');
                if (timestamp != null) {
                  DateTime dt = timestamp.toDate();
                  dateString = '${dt.day}/${dt.month}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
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
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    leading: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppConstants.successColor.withOpacity(0.1), 
                        borderRadius: BorderRadius.circular(16)
                      ),
                      child: const Icon(Icons.check_circle_rounded, color: AppConstants.successColor),
                    ),
                    title: Text(
                      appProvider.translate('ซักผ้าสำเร็จ', 'Washing Successful'), 
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: -0.5)
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        children: [
                          Icon(Icons.calendar_today_rounded, size: 12, color: Colors.grey.shade400),
                          const SizedBox(width: 4),
                          Text(dateString, style: TextStyle(color: Colors.grey.shade500, fontSize: 13, fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                    trailing: Text(
                      '-฿$price', 
                      style: const TextStyle(color: AppConstants.errorColor, fontWeight: FontWeight.bold, fontSize: 18, letterSpacing: -0.5)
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
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 28, letterSpacing: -1),
    );
  }
}
