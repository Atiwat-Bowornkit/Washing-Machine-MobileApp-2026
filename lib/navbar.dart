import 'package:flutter/material.dart';

// 🌟 นำเข้าหน้าทั้งหมดที่ Navbar ต้องกดไปหา
import 'home_screens.dart';
import 'scan_screen.dart';
import 'history_screens.dart';
import 'map_screen.dart';
import 'profile_screen.dart';

class CustomNavbar extends StatelessWidget {
  final int selectedIndex; // รับค่าว่าตอนนี้อยู่หน้าไหน

  const CustomNavbar({super.key, required this.selectedIndex});

  @override
  Widget build(BuildContext context) {
    return BottomNavigationBar(
      currentIndex: selectedIndex,
      type: BottomNavigationBarType.fixed,
      backgroundColor: Colors.white,
      selectedItemColor: Colors.blueAccent.shade700,
      unselectedItemColor: Colors.grey.shade400,
      showSelectedLabels: true,
      showUnselectedLabels: true,
      elevation: 20,
      onTap: (index) {
        // 🌟 ป้องกันการกดปุ่มหน้าเดิมซ้ำ (ไม่ให้โหลดหน้าเดิมทับตัวเอง)
        if (index == selectedIndex) return;

        if (index == 0) {
          Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (context) => const HomeScreen()), (route) => false);
        } else if (index == 1) {
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const ScanScreen()));
        } else if (index == 2) {
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const HistoryScreen()));
        } else if (index == 3) {
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const MapScreen()));
        } else if (index == 4) {
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const ProfileScreen()));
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