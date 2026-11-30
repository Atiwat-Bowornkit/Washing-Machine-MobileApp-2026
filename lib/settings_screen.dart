import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'constants.dart';
import 'app_provider.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(appProvider.translate('การตั้งค่า', 'Settings')),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          _buildSectionLabel(appProvider.translate('การแสดงผล', 'Appearance')),
          _buildGroup([
            _buildOptionPicker<bool>(
              icon: Icons.contrast_rounded,
              title: appProvider.translate('ธีม', 'Theme'),
              value: appProvider.isDarkMode,
              options: [
                (false, Icons.light_mode_outlined, appProvider.translate('สว่าง', 'Light')),
                (true, Icons.dark_mode_outlined, appProvider.translate('มืด', 'Dark')),
              ],
              onChanged: appProvider.setDarkMode,
            ),
            _buildOptionPicker<String>(
              icon: Icons.translate_rounded,
              title: appProvider.translate('ภาษา', 'Language'),
              value: appProvider.language,
              options: const [
                ('th', null, 'ภาษาไทย'),
                ('en', null, 'English'),
              ],
              onChanged: appProvider.setLanguage,
            ),
          ]).animate().fadeIn(duration: 300.ms),

          _buildSectionLabel(appProvider.translate('การแจ้งเตือน', 'Notifications')),
          _buildGroup([
            _buildRow(
              icon: Icons.notifications_none_rounded,
              title: appProvider.translate('แจ้งเตือนเมื่อซักผ้าเสร็จ', 'Notify when washing is done'),
              subtitle: appProvider.translate('แสดงการแจ้งเตือนบนเครื่องเมื่อครบเวลาซัก', 'Show a notification on this device when the cycle ends'),
              onTap: () => appProvider.setNotificationsEnabled(!appProvider.notificationsEnabled),
              trailing: Switch.adaptive(
                value: appProvider.notificationsEnabled,
                activeThumbColor: AppConstants.primaryTextOf(context),
                onChanged: appProvider.setNotificationsEnabled,
              ),
            ),
          ]).animate().fadeIn(duration: 300.ms, delay: 60.ms),

          _buildSectionLabel(appProvider.translate('เกี่ยวกับแอป', 'About')),
          _buildGroup([
            _buildRow(
              icon: Icons.description_outlined,
              title: appProvider.translate('ข้อกำหนดและเงื่อนไข', 'Terms and Conditions'),
              onTap: () => _showComingSoon(appProvider),
              showChevron: true,
            ),
            _buildRow(
              icon: Icons.privacy_tip_outlined,
              title: appProvider.translate('นโยบายความเป็นส่วนตัว', 'Privacy Policy'),
              onTap: () => _showComingSoon(appProvider),
              showChevron: true,
            ),
            _buildRow(
              icon: Icons.info_outline_rounded,
              title: appProvider.translate('เวอร์ชัน', 'Version'),
              trailing: Text(
                '1.0.0 (20260501)',
                style: TextStyle(fontSize: 13.5, color: Theme.of(context).hintColor, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
          ]).animate().fadeIn(duration: 300.ms, delay: 120.ms),
        ],
      ),
    );
  }

  void _showComingSoon(AppProvider appProvider) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(appProvider.translate('เนื้อหาส่วนนี้จะเปิดให้อ่านเร็วๆ นี้', 'This page will be available soon')),
      ));
  }

  Widget _buildSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
      child: Text(
        text,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Theme.of(context).hintColor, letterSpacing: 0.2),
      ),
    );
  }

  Widget _buildGroup(List<Widget> rows) {
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) children.add(Divider(height: 1, indent: 50, color: AppConstants.borderOf(context)));
      children.add(rows[i]);
    }

    return Material(
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        side: BorderSide(color: AppConstants.borderOf(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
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
            Icon(icon, size: 21, color: Theme.of(context).hintColor),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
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
    required IconData icon,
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
          Row(
            children: [
              Icon(icon, size: 21, color: Theme.of(context).hintColor),
              const SizedBox(width: 14),
              Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
              border: Border.all(color: AppConstants.borderOf(context)),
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
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: optionValue == value ? Theme.of(context).cardColor : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: optionValue == value ? AppConstants.borderOf(context) : Colors.transparent,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (optionIcon != null) ...[
                              Icon(
                                optionIcon,
                                size: 17,
                                color: optionValue == value ? AppConstants.primaryTextOf(context) : Theme.of(context).hintColor,
                              ),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              label,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: optionValue == value ? FontWeight.w600 : FontWeight.w500,
                                color: optionValue == value ? AppConstants.primaryTextOf(context) : Theme.of(context).hintColor,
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
