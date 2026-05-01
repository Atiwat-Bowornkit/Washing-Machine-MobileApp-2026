import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'wash_screen.dart'; 
import 'navbar.dart';
import 'app_provider.dart';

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
          style: const TextStyle(fontWeight: FontWeight.bold)
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(25, 20, 25, 10),
              child: Text(
                appProvider.translate('กำลังดำเนินการ', 'In Progress'), 
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)
              ),
            ),
            _buildActiveWashers(appProvider),

            Padding(
              padding: const EdgeInsets.fromLTRB(25, 25, 25, 10),
              child: Text(
                appProvider.translate('ประวัติที่ผ่านมา', 'Past History'), 
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)
              ),
            ),
            Expanded(child: _buildPastHistory(appProvider)),
          ],
        ),
      ),
      bottomNavigationBar: const CustomNavbar(selectedIndex: 2),
    );
  }

  Widget _buildActiveWashers(AppProvider appProvider) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('WASHER').where('Washer_status', isEqualTo: 'busy').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 25),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor, 
              borderRadius: BorderRadius.circular(20), 
              border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.1), width: 1)
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.local_laundry_service_outlined, color: Colors.grey), 
                const SizedBox(width: 10),
                Text(
                  appProvider.translate('ไม่มีเครื่องซักผ้าที่กำลังทำงาน', 'No active machines'), 
                  style: const TextStyle(color: Colors.grey)
                ),
              ],
            ),
          );
        }

        final activeMachines = snapshot.data!.docs;

        return SizedBox(
          height: 140, 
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

              return GestureDetector(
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
                child: Container(
                  width: 280,
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [Colors.blueAccent.shade700, Colors.lightBlueAccent.shade400], begin: Alignment.topLeft, end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [BoxShadow(color: Colors.blueAccent.withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 5))],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), shape: BoxShape.circle),
                        child: const Icon(Icons.sync, color: Colors.white, size: 30),
                      ),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(washerName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                            const SizedBox(height: 5),
                            Text(
                              appProvider.translate('กำลังทำงาน • เหลือเวลา', 'Working • Time left'), 
                              style: const TextStyle(color: Colors.white70, fontSize: 12)
                            ),
                    
                            if (finishTimestamp != null)
                              LiveCountdownText(finishTimestamp: finishTimestamp, appProvider: appProvider)
                            else
                              const Text('00:00', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 24)),
                          ],
                        ),
                      ),
                    ],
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
      stream: FirebaseFirestore.instance.collection('USAGE_HISTORY').where('User_ID', isEqualTo: currentUser?.uid).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Center(
            child: Text(
              appProvider.translate('คุณยังไม่มีประวัติการซักผ้า', 'No washing history yet'), 
              style: const TextStyle(color: Colors.grey)
            )
          );
        }

        var historyDocs = snapshot.data!.docs;
        historyDocs.sort((a, b) {
          var timeA = (a.data() as Map<String, dynamic>)['UsageHistory_timestamp'] as Timestamp?;
          var timeB = (b.data() as Map<String, dynamic>)['UsageHistory_timestamp'] as Timestamp?;
          if (timeA == null || timeB == null) return 0;
          return timeB.compareTo(timeA);
        });

        return ListView.builder(
          itemCount: historyDocs.length,
          padding: const EdgeInsets.symmetric(horizontal: 25.0),
          itemBuilder: (context, index) {
            var data = historyDocs[index].data() as Map<String, dynamic>;
            String washerId = data['Washer_ID'] ?? appProvider.translate('ไม่ระบุเครื่อง', 'Unknown machine');
            int price = data['UsageHistory_price'] ?? 0;
            Timestamp? timestamp = data['UsageHistory_timestamp'];
            
            String dateString = appProvider.translate('ไม่ระบุเวลา', 'Unknown time');
            if (timestamp != null) {
              DateTime dt = timestamp.toDate();
              dateString = '${dt.day}/${dt.month}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 15),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))],
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.green.withOpacity(0.1), shape: BoxShape.circle),
                  child: const Icon(Icons.check_circle, color: Colors.green),
                ),
                title: Text(
                  '${appProvider.translate('ซักผ้า', 'Washing')} ($washerId)', 
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(dateString, style: const TextStyle(color: Colors.grey, fontSize: 13)),
                ),
                trailing: Text('-฿$price', style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            );
          },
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
      _calculateTime();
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
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 24),
    );
  }
}
