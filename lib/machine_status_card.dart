import 'package:flutter/material.dart';

/// Operational state of a washing machine.
enum MachineStatus {
  available,
  washing,
  finished,
  maintenance;

  /// Parses a backend value such as `AVAILABLE` or `washing` (case-insensitive).
  /// Unknown values fall back to [MachineStatus.maintenance].
  static MachineStatus fromString(String? value) {
    final normalized = value?.trim().toLowerCase();
    return MachineStatus.values.firstWhere(
      (s) => s.name == normalized,
      orElse: () => MachineStatus.maintenance,
    );
  }
}

class _StatusStyle {
  const _StatusStyle({
    required this.background,
    required this.border,
    required this.foreground,
    required this.iconBackground,
    required this.icon,
    required this.badge,
  });

  final Color background;
  final Color border;
  final Color foreground;
  final Color iconBackground;
  final IconData icon;
  final String badge;

  static _StatusStyle of(MachineStatus status, {required bool isDark}) {
    switch (status) {
      case MachineStatus.available:
        return isDark
            ? const _StatusStyle(
                background: Color(0xFF12322A),
                border: Color(0xFF1F5A49),
                foreground: Color(0xFFD1FAE5),
                iconBackground: Color(0xFF1F5A49),
                icon: Icons.local_laundry_service_rounded,
                badge: 'ว่าง',
              )
            : const _StatusStyle(
                background: Color(0xFFDDF7EA),
                border: Color(0xFFB7EBD2),
                foreground: Color(0xFF0B5D3B),
                iconBackground: Color(0xFFB7EBD2),
                icon: Icons.local_laundry_service_rounded,
                badge: 'ว่าง',
              );
      case MachineStatus.washing:
        return isDark
            ? const _StatusStyle(
                background: Color(0xFF14294A),
                border: Color(0xFF24457A),
                foreground: Color(0xFFDBEAFE),
                iconBackground: Color(0xFF24457A),
                icon: Icons.waves_rounded,
                badge: 'กำลังซัก',
              )
            : const _StatusStyle(
                background: Color(0xFFDCEBFF),
                border: Color(0xFFBBD7FB),
                foreground: Color(0xFF123F80),
                iconBackground: Color(0xFFBBD7FB),
                icon: Icons.waves_rounded,
                badge: 'กำลังซัก',
              );
      case MachineStatus.finished:
        return isDark
            ? const _StatusStyle(
                background: Color(0xFF41300F),
                border: Color(0xFF6B4E1A),
                foreground: Color(0xFFFEF3C7),
                iconBackground: Color(0xFF6B4E1A),
                icon: Icons.check_circle_rounded,
                badge: 'ซักเสร็จ',
              )
            : const _StatusStyle(
                background: Color(0xFFFFEFCF),
                border: Color(0xFFFBDDA0),
                foreground: Color(0xFF7A3F00),
                iconBackground: Color(0xFFFBDDA0),
                icon: Icons.check_circle_rounded,
                badge: 'ซักเสร็จ',
              );
      case MachineStatus.maintenance:
        return isDark
            ? const _StatusStyle(
                background: Color(0xFF2B323D),
                border: Color(0xFF465061),
                foreground: Color(0xFFE2E8F0),
                iconBackground: Color(0xFF465061),
                icon: Icons.build_circle_rounded,
                badge: 'ปิดปรับปรุง',
              )
            : const _StatusStyle(
                background: Color(0xFFEBEEF2),
                border: Color(0xFFD5DAE1),
                foreground: Color(0xFF3B4452),
                iconBackground: Color(0xFFD5DAE1),
                icon: Icons.build_circle_rounded,
                badge: 'ปิดปรับปรุง',
              );
    }
  }
}

/// Card summarising the live state of a single washing machine.
///
/// * [machineId] is shown as the card title (e.g. `A-01`).
/// * [status] drives colour, icon and message.
/// * [timeRemaining] (minutes) is only displayed while [MachineStatus.washing].
///
/// The card adapts to the space it is given: below [compactBreakpoint] the
/// icon shrinks and padding tightens; text wraps instead of overflowing so it
/// also survives large system font sizes. A single merged semantics node
/// announces the machine, state and time for screen readers. Pass [onTap] to
/// make the card an accessible button with a ripple and focus highlight.
class MachineStatusCard extends StatelessWidget {
  const MachineStatusCard({
    super.key,
    required this.machineId,
    required this.status,
    this.timeRemaining = 0,
    this.onTap,
    this.iconBuilder,
  });

  static const double compactBreakpoint = 180;

  final String machineId;
  final MachineStatus status;
  final int timeRemaining;
  final VoidCallback? onTap;

  /// Replaces the default placeholder icon for a status. Receives the status
  /// and the colour the icon should use.
  final Widget Function(BuildContext context, MachineStatus status, Color color)?
      iconBuilder;

  String get _message {
    switch (status) {
      case MachineStatus.available:
        return 'ว่างจ้า มาซักเลย!';
      case MachineStatus.washing:
        return 'เหลืออีก ${_formatDuration(timeRemaining)}';
      case MachineStatus.finished:
        return 'ผ้าหอมฉุยรออยู่จ้า';
      case MachineStatus.maintenance:
        return 'กำลังปรับปรุง';
    }
  }

  static String _formatDuration(int minutes) {
    final m = minutes < 0 ? 0 : minutes;
    if (m < 60) return '$m นาที';
    final h = m ~/ 60;
    final rest = m % 60;
    return rest == 0 ? '$h ชั่วโมง' : '$h ชั่วโมง $rest นาที';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final style = _StatusStyle.of(status, isDark: isDark);
    final textTheme = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(24);

    final semanticsLabel = 'เครื่องซักผ้า $machineId, ${style.badge}, $_message';

    return Semantics(
      container: true,
      button: onTap != null,
      onTap: onTap,
      label: semanticsLabel,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: style.background,
            borderRadius: radius,
            border: Border.all(color: style.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.07),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < compactBreakpoint;
                  final pad = compact ? 14.0 : 20.0;
                  final iconBox = compact ? 44.0 : 56.0;

                  return Padding(
                    padding: EdgeInsets.all(pad),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _IconBadge(
                              size: iconBox,
                              background: style.iconBackground,
                              child: iconBuilder?.call(
                                    context,
                                    status,
                                    style.foreground,
                                  ) ??
                                  Icon(
                                    style.icon,
                                    color: style.foreground,
                                    size: iconBox * 0.55,
                                  ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Align(
                                alignment: Alignment.topRight,
                                child: _StatusPill(
                                  label: style.badge,
                                  color: style.foreground,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: compact ? 12 : 16),
                        Text(
                          machineId,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: (textTheme.titleLarge ?? const TextStyle())
                              .copyWith(
                            color: style.foreground,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _message,
                          style: (textTheme.bodyLarge ?? const TextStyle())
                              .copyWith(
                            color: style.foreground,
                            fontWeight: status == MachineStatus.washing
                                ? FontWeight.w600
                                : FontWeight.w500,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({
    required this.size,
    required this.background,
    required this.child,
  });

  final double size;
  final Color background;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(size * 0.36),
      ),
      child: child,
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
