import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'home_screens.dart';
import 'map_screen.dart';
import 'history_screens.dart';
import 'profile_screen.dart';
import 'scan_screen.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'animations.dart';

/// แถบล่าง 5 ช่อง + ปุ่มสแกนกลาง (CenterScanNavBar ตาม mockup 05)
/// คงชื่อคลาสเดิม — หน้าที่เรียก `CustomNavbar(selectedIndex: …)` ไม่ต้องแก้
class CustomNavbar extends StatelessWidget {
  final int selectedIndex;
  const CustomNavbar({super.key, required this.selectedIndex});

  @override
  Widget build(BuildContext context) {
    final t = Provider.of<AppProvider>(context);
    final tk = context.sak;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(4, 10, 4, bottomInset > 0 ? bottomInset : 12),
      decoration: BoxDecoration(
        color: tk.surface,
        border: Border(top: BorderSide(color: tk.divider)),
      ),
      // ความสูงคงที่ 62 — ถ้าไม่จำกัด Center ของปุ่มสแกนจะขยายเต็มจอ
      child: SizedBox(
        height: 62,
        child: Row(
        children: [
          _item(context, 0, Icons.home_outlined, Icons.home_rounded, t.translate('หน้าแรก', 'Home')),
          _item(context, 1, Icons.map_outlined, Icons.map_rounded, t.translate('แผนที่', 'Map')),
          Expanded(child: Center(child: _scanButton(context, t))),
          _item(context, 2, Icons.schedule_outlined, Icons.schedule_rounded, t.translate('ประวัติ', 'History')),
          _item(context, 4, Icons.person_outline_rounded, Icons.person_rounded, t.translate('โปรไฟล์', 'Profile')),
        ],
      ),
      ),
    );
  }

  Widget _item(BuildContext context, int index, IconData icon, IconData selectedIcon, String label) {
    final tk = context.sak;
    final selected = selectedIndex == index;
    final color = selected ? tk.primaryText : tk.text2;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            if (selected) return;
            HapticFeedback.selectionClick();
            final Widget screen = switch (index) {
              1 => const MapScreen(),
              2 => const HistoryScreen(),
              4 => const ProfileScreen(),
              _ => const HomeScreen(),
            };
            Navigator.pushReplacement(context, fadeRoute(screen));
          },
          child: ExcludeSemantics(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: 60,
                  height: 32,
                  decoration: BoxDecoration(
                    color: selected ? tk.soft : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(selected ? selectedIcon : icon, size: 22, color: color),
                ),
                const SizedBox(height: 4),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: color)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _scanButton(BuildContext context, AppProvider t) {
    final tk = context.sak;
    return PressableScale(
      pressedScale: 0.9,
      child: Semantics(
        button: true,
        label: t.translate('สแกน QR', 'Scan QR'),
        child: GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            Navigator.push(context, smoothRoute(const ScanScreen()));
          },
          child: Container(
            width: 60,
            height: 52,
            decoration: BoxDecoration(
              color: tk.primaryFill,
              borderRadius: BorderRadius.circular(18),
              boxShadow: tk.isDark ? null : [BoxShadow(color: AppColors.primary.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))],
            ),
            child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 26),
          ),
        ),
      ),
    );
  }
}
