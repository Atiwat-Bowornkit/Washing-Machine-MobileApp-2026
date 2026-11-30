import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import 'home_screens.dart';
import 'map_screen.dart';
import 'history_screens.dart';
import 'profile_screen.dart';
import 'scan_screen.dart';
import 'app_provider.dart';
import 'constants.dart';
import 'animations.dart';

class CustomNavbar extends StatelessWidget {
  final int selectedIndex;
  const CustomNavbar({super.key, required this.selectedIndex});

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Container(
      padding: const EdgeInsets.only(bottom: 6, top: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: Border(top: BorderSide(color: AppConstants.borderOf(context))),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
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
    Color activeColor = AppConstants.primaryTextOf(context);
    
    return PressableScale(
      pressedScale: 0.85,
      child: InkWell(
      onTap: () {
        if (isSelected) return;
        HapticFeedback.selectionClick();
        Widget screen;
        switch (index) {
          case 0: screen = const HomeScreen(); break;
          case 1: screen = const MapScreen(); break;
          case 2: screen = const HistoryScreen(); break;
          case 4: screen = const ProfileScreen(); break;
          default: screen = const HomeScreen();
        }
        Navigator.pushReplacement(context, fadeRoute(screen));
      },
      borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(
                color: isSelected ? activeColor.withValues(alpha: 0.12) : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isSelected ? selectedIcon : unselectedIcon,
                color: isSelected ? activeColor : Theme.of(context).hintColor,
                size: 22,
              ),
            )
                .animate(target: isSelected ? 1 : 0)
                .scaleXY(begin: 1, end: 1.05, duration: 300.ms, curve: Curves.easeOutBack),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                color: isSelected ? activeColor : Theme.of(context).hintColor,
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildScanButton(BuildContext context) {
    return PressableScale(
      pressedScale: 0.85,
      child: GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.push(context, smoothRoute(const ScanScreen()));
      },
      child: Container(
        width: 52,
        height: 44,
        decoration: BoxDecoration(
          color: AppConstants.primaryOf(context),
          borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
        ),
        child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 24),
      ),
      ),
    );
  }
}
