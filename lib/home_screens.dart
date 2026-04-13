import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dormitory_detail_screen.dart';
import 'history_screens.dart';  
import 'topup_screen.dart'; 
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  final User? currentUser = FirebaseAuth.instance.currentUser;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildWalletCard(),
            _buildDormListHeader(),
            Expanded(child: _buildDormList()),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNavigationBar(context),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(25, 20, 25, 15),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.blueAccent, width: 2),
            ),
            child: const CircleAvatar(
              backgroundColor: Colors.white,
              child: Icon(Icons.person, color: Colors.blueAccent),
            ),
          ),
          const SizedBox(width: 15),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('สวัสดี,', style: TextStyle(fontSize: 14, color: Colors.black54)),
              StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance.collection('USER').doc(currentUser?.uid).snapshots(),
                builder: (context, snapshot) {
                  String userName = 'กำลังโหลด...';
                  if (snapshot.hasData && snapshot.data!.exists) {
                    var data = snapshot.data!.data() as Map<String, dynamic>;
                    userName = data['User_name'] ?? 'ผู้ใช้ทั่วไป';
                  }
                  return Text(userName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87));
                },
              ),
            ],
          ),
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.redAccent),
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildWalletCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 25.0, vertical: 10),
      padding: const EdgeInsets.all(25.0),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.blueAccent.shade700, Colors.lightBlueAccent.shade400],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: Colors.blueAccent.withOpacity(0.3), blurRadius: 15, offset: const Offset(0, 8)),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('ยอดเงินคงเหลือ', style: TextStyle(fontSize: 14, color: Colors.white70)),
              const SizedBox(height: 5),
              StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance.collection('USER').doc(currentUser?.uid).snapshots(),
                builder: (context, snapshot) {
                  String balance = '0';
                  if (snapshot.hasData && snapshot.data!.exists) {
                    var data = snapshot.data!.data() as Map<String, dynamic>;
                    balance = data['User_balance']?.toString() ?? '0';
                  }
                  return Text('฿ $balance', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white));
                },
              ),
            ],
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.blueAccent.shade700,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              elevation: 0,
            ),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const TopupScreen()),
              );
            },
            child: const Text('+ เติมเงิน', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildDormListHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(25, 25, 25, 15),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('เลือกหอพัก', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
          Text('ดูทั้งหมด', style: TextStyle(fontSize: 14, color: Colors.blueAccent.shade700, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildDormList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('DORMITORY').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) return const Center(child: Text('ไม่มีข้อมูลหอพัก'));

        final dorms = snapshot.data!.docs;

        return ListView.builder(
          itemCount: dorms.length,
          padding: const EdgeInsets.symmetric(horizontal: 25.0),
          itemBuilder: (context, index) {
            var dormData = dorms[index].data() as Map<String, dynamic>;
            String dormName = dormData['Dormitory_name'] ?? 'ไม่ระบุ';
            String dormAddress = dormData['Dormitory_address'] ?? 'ไม่ระบุ';
            String dormId = dorms[index].id;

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
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(15)),
                  child: Icon(Icons.domain, color: Colors.blueAccent.shade700),
                ),
                title: Text(dormName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on, size: 14, color: Colors.grey),
                      const SizedBox(width: 4),
                      Expanded(child: Text(dormAddress, style: const TextStyle(color: Colors.grey, fontSize: 13), overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                ),
                trailing: const Icon(Icons.chevron_right, color: Colors.black26),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => DormitoryDetailScreen(dormName: dormName, dormId: dormId)),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildBottomNavigationBar(BuildContext context) {
    return BottomNavigationBar(
      currentIndex: _selectedIndex,
      type: BottomNavigationBarType.fixed,
      backgroundColor: Colors.white,
      selectedItemColor: Colors.blueAccent.shade700,
      unselectedItemColor: Colors.grey.shade400,
      showSelectedLabels: true,
      showUnselectedLabels: true,
      elevation: 20,
      onTap: (index) {
        if (index == 2) {
          Navigator.push(context, MaterialPageRoute(builder: (context) => const HistoryScreen()));
        } else {
          setState(() => _selectedIndex = index);
        }
      },
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'หน้าแรก'),
        BottomNavigationBarItem(icon: Icon(Icons.qr_code_scanner_rounded), label: 'สแกน'),
        BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: 'ประวัติ'),
        BottomNavigationBarItem(icon: Icon(Icons.person_rounded), label: 'ฉัน'),
      ],
    );
  }
}