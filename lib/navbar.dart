import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'home_screens.dart';
import 'map_screen.dart';
import 'history_screens.dart';
import 'profile_screen.dart';
import 'scan_screen.dart';
import 'app_provider.dart';

class CustomNavbar extends StatelessWidget {
  final int selectedIndex;
  const CustomNavbar({super.key, required this.selectedIndex});

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildNavItem(context, 0, Icons.home_rounded, Icons.home_outlined, appProvider.translate('หน้าแรก', 'Home')),
              _buildNavItem(context, 1, Icons.map_rounded, Icons.map_outlined, appProvider.translate('แผนที่', 'Map')),
              _buildScanButton(context),
              _buildNavItem(context, 2, Icons.history_rounded, Icons.history_outlined, appProvider.translate('ประวัติ', 'History')),
              _buildNavItem(context, 4, Icons.person_rounded, Icons.person_outline_rounded, appProvider.translate('โปรไฟล์', 'Profile')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(BuildContext context, int index, IconData selectedIcon, IconData unselectedIcon, String label) {
    bool isSelected = selectedIndex == index;
    return GestureDetector(
      onTap: () {
        if (isSelected) return;
        Widget screen;
        switch (index) {
          case 0: screen = const HomeScreen(); break;
          case 1: screen = const MapScreen(); break;
          case 2: screen = const HistoryScreen(); break;
          case 4: screen = const ProfileScreen(); break;
          default: screen = const HomeScreen();
        }
        Navigator.pushReplacement(context, PageRouteBuilder(pageBuilder: (context, anim1, anim2) => screen, transitionDuration: Duration.zero));
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isSelected ? selectedIcon : unselectedIcon,
            color: isSelected ? Colors.blue.shade700 : Colors.grey,
            size: 26,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected ? Colors.blue.shade700 : Colors.grey,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScanButton(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const ScanScreen())),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.blue.shade700,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.blue.shade700.withOpacity(0.3),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 28),
      ),
    );
  }
}
