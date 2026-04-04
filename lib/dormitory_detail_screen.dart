import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class DormitoryDetailScreen extends StatefulWidget {
  final String dormName; 
  final String dormId; // 🌟 รับ ID หอพักมาเพื่อใช้ค้นหาเครื่องซักผ้า

  const DormitoryDetailScreen({super.key, required this.dormName, required this.dormId});

  @override
  State<DormitoryDetailScreen> createState() => _DormitoryDetailScreenState();
}

class _DormitoryDetailScreenState extends State<DormitoryDetailScreen> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context),
            _buildTitleHeader(),
            Expanded(child: _buildMachineList()),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  // ==========================================
  // ส่วนที่ 1: Header
  // ==========================================
  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 15.0),
      child: Row(
        children: [
          const CircleAvatar(
            backgroundColor: Colors.black12,
            child: Icon(Icons.person_outline, color: Colors.black),
          ),
          const SizedBox(width: 10),
          const Text('ผู้ใช้', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const Spacer(),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('กลับ', style: TextStyle(color: Colors.redAccent, fontSize: 16)),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // ส่วนที่ 2: แถบชื่อหอพัก
  // ==========================================
  Widget _buildTitleHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 20),
      color: Colors.cyan.shade50,
      child: Text(
        widget.dormName,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
    );
  }

  // ==========================================
  // ส่วนที่ 3: รายการเครื่องซักผ้า
  // ==========================================
  Widget _buildMachineList() {
    return StreamBuilder<QuerySnapshot>(
      // 🌟 วิ่งไปหาตาราง WASHER และกรองเอาเฉพาะเครื่องที่มี Dormitory_ID ตรงกับหอพักที่เรากดเข้ามา
      stream: FirebaseFirestore.instance
          .collection('WASHER')
          .where('Dormitory_ID', isEqualTo: widget.dormId) 
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Center(
            child: Text('ยังไม่มีข้อมูลเครื่องซักผ้าใน\n${widget.dormName}', 
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey, fontSize: 16)),
          );
        }

        final machines = snapshot.data!.docs;

        return ListView.builder(
          itemCount: machines.length,
          padding: const EdgeInsets.all(20.0),
          itemBuilder: (context, index) {
            var data = machines[index].data() as Map<String, dynamic>;

            // ดึงข้อมูล (ถ้าไม่มีใน Firebase ให้แสดงค่า Default แทน)
            String washerName = data['Washer_name'] ?? 'ไม่ระบุชื่อเครื่อง';
            String location = data['Washer_location'] ?? 'ไม่ระบุชั้น';
            String status = data['Washer_status'] ?? 'ready';
            String time = data['Washer_time'] ?? ''; // เวลาที่เหลือ (ถ้ามี)
            int price = data['Washer_price'] ?? 0; // เผื่อเอาไว้โชว์ราคา

            bool isReady = (status == 'ready');

            return Container(
              margin: const EdgeInsets.only(bottom: 15),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
                boxShadow: [
                  BoxShadow(color: Colors.grey.shade200, blurRadius: 5, offset: const Offset(0, 3)),
                ],
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.local_laundry_service, size: 30, color: Colors.black54),
                ),
                title: Text('$washerName ($price บาท)', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Row(
                  children: [
                    const Icon(Icons.location_on, size: 14, color: Colors.black54),
                    const SizedBox(width: 5),
                    Text('📍 ${widget.dormName} $location'),
                  ],
                ),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: isReady ? Colors.green.shade50 : Colors.red.shade50,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: isReady ? Colors.green : Colors.redAccent),
                  ),
                  child: Text(
                    isReady ? 'พร้อม' : time,
                    style: TextStyle(
                      color: isReady ? Colors.green : Colors.redAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                onTap: () {
                  if (isReady) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('เลือก $washerName แล้ว'), backgroundColor: Colors.green),
                    );
                  } else {
                    _showBusyDialog(context);
                  }
                },
              ),
            );
          },
        );
      },
    );
  }

  // ==========================================
  // ส่วนที่ 4: Popup แจ้งเตือน
  // ==========================================
  void _showBusyDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.all(25.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'เครื่องซักผ้านี้มีผู้ใช้งานอยู่\nหรือไม่พร้อมใช้งาน\nโปรดเลือกเครื่องซักผ้า\nที่พร้อมใช้งาน',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, height: 1.5),
                ),
                const SizedBox(height: 25),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('ออก', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==========================================
  // ส่วนที่ 5: แถบเมนูด้านล่าง
  // ==========================================
  Widget _buildBottomNavigationBar() {
    return BottomNavigationBar(
      currentIndex: _selectedIndex,
      type: BottomNavigationBarType.fixed,
      selectedItemColor: Colors.blueAccent,
      unselectedItemColor: Colors.black54,
      showSelectedLabels: false,
      showUnselectedLabels: false,
      onTap: (index) => setState(() => _selectedIndex = index),
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.home_outlined, size: 30), label: 'Home'),
        BottomNavigationBarItem(icon: Icon(Icons.qr_code_scanner, size: 30), label: 'Scan'),
        BottomNavigationBarItem(icon: Icon(Icons.access_time, size: 30), label: 'History'),
        BottomNavigationBarItem(icon: Icon(Icons.location_on_outlined, size: 30), label: 'Map'),
        BottomNavigationBarItem(icon: Icon(Icons.person_outline, size: 30), label: 'Profile'),
      ],
    );
  }
}