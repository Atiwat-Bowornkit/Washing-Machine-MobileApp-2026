import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'wash_screen.dart'; 
import 'map_screen.dart';
import 'home_screens.dart';
import 'history_screens.dart';
import 'scan_screen.dart';
import 'navbar.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  int _selectedIndex = 2; 
  final User? currentUser = FirebaseAuth.instance.currentUser;
  


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false, 
        title: const Text('ประวัติการใช้งาน', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(25, 20, 25, 10),
              child: Text('กำลังดำเนินการ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
            ),
            _buildActiveWashers(),

            const Padding(
              padding: EdgeInsets.fromLTRB(25, 25, 25, 10),
              child: Text('ประวัติที่ผ่านมา', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
            ),
            Expanded(child: _buildPastHistory()),
          ],
        ),
      ),
      bottomNavigationBar: const CustomNavbar(selectedIndex: 2),
    );
  }

  Widget _buildActiveWashers() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('WASHER').where('Washer_status', isEqualTo: 'busy').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 25),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.grey.shade200, width: 1)),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.local_laundry_service_outlined, color: Colors.grey), SizedBox(width: 10),
                Text('ไม่มีเครื่องซักผ้าที่กำลังทำงาน', style: TextStyle(color: Colors.grey)),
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
              String dormId = data['Dormitory_ID'] ?? ''; // 🌟 ดึง DormId มาด้วย
              String washerName = data['Washer_name'] ?? 'Machine';
              String location = data['Washer_location'] ?? 'ไม่ระบุตำแหน่ง';
              int price = int.tryParse(data['Washer_price']?.toString() ?? '40') ?? 40;
              
              // 🌟 ดึง Timestamp จาก Firebase มาคำนวณเวลาที่เหลือ
              Timestamp? finishTimestamp = data['Washer_finish_time'];
              String displayTime = "00:00";
              
              if (finishTimestamp != null) {
                Duration remaining = finishTimestamp.toDate().difference(DateTime.now());
                if (remaining.isNegative) {
                  displayTime = "เสร็จสิ้นแล้ว";
                } else {
                  displayTime = "${remaining.inMinutes.toString().padLeft(2, '0')}:${(remaining.inSeconds % 60).toString().padLeft(2, '0')}";
                }
              }

              return GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => WashScreen(
                        washerId: washerId,
                        dormitoryId: dormId, // 🌟 ส่ง DormId ไปด้วย
                        washerName: washerName,
                        location: location,
                        price: price,
                        initialStatus: 'busy',
                        initialFinishTime: finishTimestamp, // 🌟 ส่ง Timestamp ตามไป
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
                            const Text('กำลังทำงาน • เหลือเวลา', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    
                            if (finishTimestamp != null)
                              LiveCountdownText(finishTimestamp: finishTimestamp)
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

  Widget _buildPastHistory() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('USAGE_HISTORY').where('User_ID', isEqualTo: currentUser?.uid).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) return const Center(child: Text('คุณยังไม่มีประวัติการซักผ้า', style: TextStyle(color: Colors.grey)));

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
            String washerId = data['Washer_ID'] ?? 'ไม่ระบุเครื่อง';
            int price = data['UsageHistory_price'] ?? 0;
            Timestamp? timestamp = data['UsageHistory_timestamp'];
            
            String dateString = 'ไม่ระบุเวลา';
            if (timestamp != null) {
              DateTime dt = timestamp.toDate();
              dateString = '${dt.day}/${dt.month}/${dt.year} เวลา ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} น.';
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 15),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))],
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.green.shade50, shape: BoxShape.circle),
                  child: const Icon(Icons.check_circle, color: Colors.green),
                ),
                title: Text('ซักผ้า ($washerId)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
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

  Widget _buildBottomNavigationBar(BuildContext context) {
    return BottomNavigationBar(
      currentIndex: 2, // 🌟 ลำดับที่ 2 คือประวัติ
      type: BottomNavigationBarType.fixed,
      backgroundColor: Colors.white,
      selectedItemColor: Colors.blueAccent.shade700,
      unselectedItemColor: Colors.grey.shade400,
      showSelectedLabels: true,
      showUnselectedLabels: true,
      elevation: 20,
      onTap: (index) {
        if (index == 0) {
          // 🌟 กดกลับหน้าแรก: ต้องใช้ pushAndRemoveUntil เพื่อล้างประวัติหน้าจอทิ้งให้หมด
          Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (context) => const HomeScreen()), (route) => false);
        } else if (index == 1) {
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const ScanScreen()));
        } else if (index == 3) {
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const MapScreen()));
        }
      },
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'หน้าแรก'),
        BottomNavigationBarItem(icon: Icon(Icons.qr_code_scanner_rounded), label: 'สแกน'),
        BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: 'ประวัติ'),
        BottomNavigationBarItem(icon: Icon(Icons.map_rounded), label: 'แผนที่'),
        BottomNavigationBarItem(icon: Icon(Icons.person_rounded), label: 'ฉัน'),
      ],
    );
  }
}
// ==========================================
// Widget พิเศษสำหรับนับเวลาถอยหลังโดยเฉพาะ (ไม่กวนหน้าหลัก)
// ==========================================
class LiveCountdownText extends StatefulWidget {
  final Timestamp finishTimestamp;

  const LiveCountdownText({super.key, required this.finishTimestamp});

  @override
  State<LiveCountdownText> createState() => _LiveCountdownTextState();
}

class _LiveCountdownTextState extends State<LiveCountdownText> {
  Timer? _timer;
  String _displayTime = "00:00";

  @override
  void initState() {
    super.initState();
    _calculateTime(); // คำนวณครั้งแรกทันที
    
    // ตั้งเวลาให้อัปเดตเฉพาะตัวเองทุก 1 วินาที
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _calculateTime();
    });
  }

  void _calculateTime() {
    Duration remaining = widget.finishTimestamp.toDate().difference(DateTime.now());
    
    if (remaining.isNegative) {
      if (_displayTime != "เสร็จสิ้นแล้ว") {
        if (mounted) setState(() => _displayTime = "เสร็จสิ้นแล้ว");
      }
      _timer?.cancel(); // หมดเวลาแล้วหยุดการทำงาน Timer
    } else {
      String newTime = "${remaining.inMinutes.toString().padLeft(2, '0')}:${(remaining.inSeconds % 60).toString().padLeft(2, '0')}";
      if (_displayTime != newTime && mounted) {
        setState(() => _displayTime = newTime); // รีเฟรชแค่ข้อความตรงนี้!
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