import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dormitory_detail_screen.dart'; // ดึงหน้า Home2 มาใช้

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  final User? currentUser = FirebaseAuth.instance.currentUser; // ดึงข้อมูล User ที่ล็อกอินอยู่

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildWalletCard(),
            _buildDormListHeader(),
            Expanded(child: _buildDormList()), // ให้รายการหอพักกินพื้นที่ที่เหลือ
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  // ==========================================
  // ส่วนที่ 1: Header (ชื่อผู้ใช้จาก Firebase)
  // ==========================================
  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 15.0),
      child: Row(
        children: [
          const CircleAvatar(
            backgroundColor: Colors.black12,
            child: Icon(Icons.person_outline, color: Colors.black),
          ),
          const SizedBox(width: 10),
          // ดึงชื่อ User_name แบบ Real-time
          StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance.collection('USER').doc(currentUser?.uid).snapshots(),
            builder: (context, snapshot) {
              String userName = 'กำลังโหลด...';
              if (snapshot.hasData && snapshot.data!.exists) {
                var data = snapshot.data!.data() as Map<String, dynamic>;
                userName = data['User_name'] ?? 'ผู้ใช้ทั่วไป';
              }
              return Text(userName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold));
            },
          ),
          const Spacer(),
          TextButton(
            onPressed: () async {
              // ปุ่มออกจากระบบชั่วคราว เพื่อให้คุณสลับบัญชีเทสต์ได้
              await FirebaseAuth.instance.signOut();
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('ออกจากระบบ', style: TextStyle(color: Colors.redAccent, fontSize: 14)),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // ส่วนที่ 2: Wallet (ยอดเงินจาก User_balance)
  // ==========================================
  Widget _buildWalletCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20.0),
      padding: const EdgeInsets.all(20.0),
      decoration: BoxDecoration(
        color: Colors.cyan.shade50,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_wallet_outlined, size: 30, color: Colors.black54),
              const SizedBox(width: 15),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('ยอดเงินคงเหลือ', style: TextStyle(fontSize: 14, color: Colors.black54)),
                  // ดึงยอดเงิน User_balance แบบ Real-time
                  StreamBuilder<DocumentSnapshot>(
                    stream: FirebaseFirestore.instance.collection('USER').doc(currentUser?.uid).snapshots(),
                    builder: (context, snapshot) {
                      String balance = '0';
                      if (snapshot.hasData && snapshot.data!.exists) {
                        var data = snapshot.data!.data() as Map<String, dynamic>;
                        balance = data['User_balance']?.toString() ?? '0';
                      }
                      return Text('$balance บาท', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold));
                    },
                  ),
                ],
              ),
            ],
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade300,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              elevation: 0,
            ),
            onPressed: () {
              // TODO: ไปหน้าเติมเงิน
            },
            child: const Text('+ เติมเงิน'),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // ส่วนที่ 3: หัวข้อรายการหอพัก
  // ==========================================
  Widget _buildDormListHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 25, 20, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('รายการหอพัก', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          GestureDetector(
            onTap: () {},
            child: const Text('ดูทั้งหมด >>', style: TextStyle(fontSize: 14, color: Colors.black54)),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // ส่วนที่ 4: รายการหอพัก (ดึงจาก Collection dormitories)
  // ==========================================
  Widget _buildDormList() {
    return StreamBuilder<QuerySnapshot>(
      // ดึงข้อมูลหอพักทั้งหมดมาแสดง
      stream: FirebaseFirestore.instance.collection('DORMITORY').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const Center(child: Text('ยังไม่มีข้อมูลหอพักในระบบ', style: TextStyle(color: Colors.grey)));
        }

        final dorms = snapshot.data!.docs;

        return ListView.builder(
          itemCount: dorms.length,
          padding: const EdgeInsets.symmetric(horizontal: 20.0),
           itemBuilder: (context, index) {
            // ดึงข้อมูลแต่ละรายการแปลงเป็น Map
            var dormData = dorms[index].data() as Map<String, dynamic>;
            String dormName = dormData['Dormitory_name'] ?? 'ไม่ระบุชื่อหอพัก';
            String dormAddress = dormData['Dormitory_address'] ?? 'ไม่ระบุที่อยู่';
            
            // 🌟 1. เพิ่มบรรทัดนี้: ดึง ID ของ Document หอพักออกมา
            String dormId = dorms[index].id; 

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
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
                leading: const Icon(Icons.home_outlined, size: 35, color: Colors.black87),
                title: Text(dormName, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Row(
                  children: [
                    const Icon(Icons.location_on, size: 14, color: Colors.black54),
                    const SizedBox(width: 5),
                    Text(dormAddress, style: const TextStyle(color: Colors.black54)),
                  ],
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.black45),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      // 🌟 2. แก้ตรงนี้: ส่ง dormId พ่วงไปด้วย!
                      builder: (context) => DormitoryDetailScreen(
                        dormName: dormName,
                        dormId: dormId, 
                      ),
                    ),
                  );
                },
              ),
            );
          },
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
      onTap: (index) {
        setState(() {
          _selectedIndex = index;
        });
      },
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