import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'home_screens.dart';
import 'map_screen.dart';
import 'history_screens.dart';
import 'profile_screen.dart';
import 'scan_screen.dart';
import 'app_provider.dart';
import 'constants.dart';

class CustomNavbar extends StatelessWidget {
  final int selectedIndex;
  const CustomNavbar({super.key, required this.selectedIndex});

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Container(
      padding: const EdgeInsets.only(bottom: 10, top: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(Theme.of(context).brightness == Brightness.dark ? 0.2 : 0.04),
            blurRadius: 20,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildNavItem(context, 0, Icons.grid_view_rounded, Icons.grid_view_rounded, appProvider.translate('หน้าแรก', 'Home')),
              _buildNavItem(context, 1, Icons.map_rounded, Icons.map_rounded, appProvider.translate('แผนที่', 'Map')),
              _buildScanButton(context),
              _buildNavItem(context, 2, Icons.history_rounded, Icons.history_rounded, appProvider.translate('ประวัติ', 'History')),
              _buildNavItem(context, 4, Icons.person_rounded, Icons.person_rounded, appProvider.translate('โปรไฟล์', 'Profile')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(BuildContext context, int index, IconData selectedIcon, IconData unselectedIcon, String label) {
    bool isSelected = selectedIndex == index;
    Color activeColor = AppConstants.primaryColor;
    
    return InkWell(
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
        Navigator.pushReplacement(context, PageRouteBuilder(
          pageBuilder: (context, anim1, anim2) => screen, 
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
        ));
      },
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSelected ? selectedIcon : unselectedIcon,
              color: isSelected ? activeColor : Theme.of(context).hintColor.withOpacity(0.5),
              size: 24,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? activeColor : Theme.of(context).hintColor.withOpacity(0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScanButton(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const ScanScreen())),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppConstants.primaryColor, AppConstants.accentColor],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: AppConstants.primaryColor.withOpacity(0.3),
              blurRadius: 15,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 28),
      ),
    );
  }
}
