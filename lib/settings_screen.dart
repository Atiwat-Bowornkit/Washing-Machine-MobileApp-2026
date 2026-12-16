import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'constants.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'hero_kit.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final tk = context.sak;

    return HeroPage(
      heroHeight: 176,
      overlap: 40,
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeroTopBar(leading: HeroIconButton.back(context), title: appProvider.translate('การตั้งค่า', 'Settings')),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                const Icon(Icons.wb_sunny_outlined, size: 22, color: AppColors.warm),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(appProvider.translate('ปรับแอปให้เหมาะกับการใช้งานของคุณ', 'Make the app work the way you like'),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted)),
                ),
              ],
            ),
          ),
        ],
      ),
      children: [
        _buildGroup(appProvider.translate('การแสดงผล', 'Appearance'), [
          _buildOptionPicker<bool>(
            title: appProvider.translate('ธีม', 'Theme'),
            value: appProvider.isDarkMode,
            options: [
              (false, Icons.light_mode_outlined, appProvider.translate('สว่าง', 'Light')),
              (true, Icons.dark_mode_outlined, appProvider.translate('มืด', 'Dark')),
            ],
            onChanged: appProvider.setDarkMode,
          ),
          _buildOptionPicker<String>(
            title: appProvider.translate('ภาษา', 'Language'),
            value: appProvider.language,
            options: const [
              ('th', null, 'ไทย'),
              ('en', null, 'English'),
            ],
            onChanged: appProvider.setLanguage,
          ),
        ], overlap: true)
            .animate()
            .fadeIn(duration: 300.ms),
        const SizedBox(height: 14),
        _buildGroup(appProvider.translate('การแจ้งเตือน', 'Notifications'), [
          _buildRow(
            icon: Icons.notifications_none_rounded,
            title: appProvider.translate('แจ้งเตือนเมื่อซักผ้าเสร็จ', 'Notify when washing is done'),
            subtitle: appProvider.translate('แสดงการแจ้งเตือนบนเครื่องเมื่อครบเวลาซัก', 'Show a notification on this device when the cycle ends'),
            onTap: () => appProvider.setNotificationsEnabled(!appProvider.notificationsEnabled),
            trailing: Switch.adaptive(
              value: appProvider.notificationsEnabled,
              activeThumbColor: Colors.white,
              activeTrackColor: tk.primaryFill,
              onChanged: appProvider.setNotificationsEnabled,
            ),
          ),
        ]).animate().fadeIn(duration: 300.ms, delay: 60.ms),
        const SizedBox(height: 14),
        _buildGroup(appProvider.translate('เกี่ยวกับแอป', 'About'), [
          _buildRow(
            icon: Icons.description_outlined,
            title: appProvider.translate('ข้อกำหนดและเงื่อนไข', 'Terms and Conditions'),
            onTap: () => _showComingSoon(appProvider),
            showChevron: true,
          ),
          _buildRow(
            icon: Icons.shield_outlined,
            title: appProvider.translate('นโยบายความเป็นส่วนตัว', 'Privacy Policy'),
            onTap: () => _showComingSoon(appProvider),
            showChevron: true,
          ),
          _buildRow(
            icon: Icons.info_outline_rounded,
            title: appProvider.translate('เวอร์ชัน', 'Version'),
            trailing: Text(
              AppConstants.appVersion,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: tk.text2, fontFeatures: AppText.tabular),
            ),
          ),
        ]).animate().fadeIn(duration: 300.ms, delay: 120.ms),
      ],
    );
  }

  void _showComingSoon(AppProvider appProvider) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(appProvider.translate('เนื้อหาส่วนนี้จะเปิดให้อ่านเร็วๆ นี้', 'This page will be available soon')),
      ));
  }

  Widget _buildGroup(String title, List<Widget> rows, {bool overlap = false}) {
    final tk = context.sak;
    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
        child: Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tk.text2)),
      ),
    ];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) children.add(Divider(height: 1, indent: 16, endIndent: 16, color: tk.divider));
      children.add(rows[i]);
    }
    final column = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    return overlap ? OverlapCard(padding: EdgeInsets.zero, child: column) : SoftCard(padding: EdgeInsets.zero, child: column);
  }

  Widget _buildRow({
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
    bool showChevron = false,
  }) {
    return InkWell(
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap();
            },
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: subtitle != null ? 12 : 14),
        child: Row(
          children: [
            Icon(icon, size: 22, color: context.sak.primaryText),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.sak.ink)),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(subtitle, style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor, height: 1.35)),
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing],
            if (showChevron) Icon(Icons.chevron_right_rounded, color: Theme.of(context).hintColor.withValues(alpha: 0.6)),
          ],
        ),
      ),
    );
  }

  /// แถวที่มีหัวข้อด้านบน และตัวเลือกแบบแบ่งช่องด้านล่าง
  Widget _buildOptionPicker<T>({
    required String title,
    required T value,
    required List<(T, IconData?, String)> options,
    required ValueChanged<T> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.sak.ink)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: context.sak.isDark ? context.sak.soft : AppColors.neutralSoft,
              borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
            ),
            child: Row(
              children: [
                for (final (optionValue, optionIcon, label) in options)
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        if (optionValue == value) return;
                        HapticFeedback.selectionClick();
                        onChanged(optionValue);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        height: 44,
                        decoration: BoxDecoration(
                          color: optionValue == value ? context.sak.surface : Colors.transparent,
                          borderRadius: BorderRadius.circular(11),
                          boxShadow: optionValue == value && !context.sak.isDark ? AppShadow.card : null,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (optionIcon != null) ...[
                              Icon(
                                optionIcon,
                                size: 17,
                                color: optionValue == value ? context.sak.ink : context.sak.text2,
                              ),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              label,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: optionValue == value ? FontWeight.w700 : FontWeight.w500,
                                color: optionValue == value ? context.sak.ink : context.sak.text2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
