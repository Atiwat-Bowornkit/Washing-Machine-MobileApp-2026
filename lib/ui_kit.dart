import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import 'constants.dart';

// ============================================================
// ตัวโหลดของแอป: ฟองน้ำ 3 ลูกเด้งขึ้นลง (แทน CircularProgressIndicator ทั่วไป)
// ============================================================
class AppLoader extends StatefulWidget {
  final double size;
  final Color? color;

  const AppLoader({super.key, this.size = 36, this.color});

  @override
  State<AppLoader> createState() => _AppLoaderState();
}

class _AppLoaderState extends State<AppLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? AppConstants.primaryTextOf(context);
    final dot = widget.size / 3.6;
    return SizedBox(
      width: widget.size,
      height: widget.size * 0.7,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: List.generate(3, (i) {
              // คลื่นไซน์เหลื่อมเฟสกัน → ฟองลอยขึ้นทีละลูก
              final t = (_c.value - i * 0.18) % 1.0;
              final double wave = math.max(0.0, math.sin(t * math.pi * 2));
              return Transform.translate(
                offset: Offset(0, -wave * widget.size * 0.18),
                child: Container(
                  width: dot,
                  height: dot,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: 0.45 + 0.55 * wave),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}

/// ตัวโหลดเต็มพื้นที่ + ข้อความ (ใช้แทน Center(child: CircularProgressIndicator()))
class AppLoadingView extends StatelessWidget {
  final String? message;
  const AppLoadingView({super.key, this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppLoader(),
          if (message != null) ...[
            const SizedBox(height: 14),
            Text(message!, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
          ],
        ],
      ),
    ).animate().fadeIn(duration: 250.ms);
  }
}

// ============================================================
// Skeleton (โครงร่างตอนโหลด + แสงวิ่ง)
// ============================================================
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;

  const SkeletonBox({super.key, this.width, required this.height, this.radius = 8});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFE8EEF3),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// ห่อ skeleton ทั้งก้อนให้มีแสงวิ่งผ่านพร้อมกัน
class Shimmer extends StatelessWidget {
  final Widget child;
  const Shimmer({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return child
        .animate(onPlay: (c) => c.repeat())
        .shimmer(
          duration: 1300.ms,
          color: isDark ? Colors.white.withValues(alpha: 0.10) : Colors.white.withValues(alpha: 0.75),
        );
  }
}

class _SkeletonCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const _SkeletonCard({required this.child, this.padding = const EdgeInsets.all(10)});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(color: AppConstants.borderOf(context)),
      ),
      child: child,
    );
  }
}

/// การ์ดหอพักแบบแถว (รูปเล็กซ้าย) — หน้าแรก
class DormRowSkeleton extends StatelessWidget {
  const DormRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const _SkeletonCard(
      child: Row(
        children: [
          SkeletonBox(width: 72, height: 72, radius: 10),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 150, height: 14),
                SizedBox(height: 8),
                SkeletonBox(height: 11),
                SizedBox(height: 8),
                SkeletonBox(width: 60, height: 11),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// การ์ดหอพักแบบรูปใหญ่ — หน้าหอพักทั้งหมด
class DormCardSkeleton extends StatelessWidget {
  const DormCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return _SkeletonCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(aspectRatio: 2.2, child: SkeletonBox(height: double.infinity, radius: 0)),
            Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 170, height: 15),
                  SizedBox(height: 8),
                  SkeletonBox(width: 100, height: 11),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// การ์ดเครื่องซักผ้า — หน้ารายละเอียดหอ
class WasherTileSkeleton extends StatelessWidget {
  const WasherTileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const _SkeletonCard(
      padding: EdgeInsets.all(14),
      child: Column(
        children: [
          Row(
            children: [
              SkeletonBox(width: 44, height: 44, radius: 10),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 110, height: 14),
                    SizedBox(height: 8),
                    SkeletonBox(width: 180, height: 11),
                  ],
                ),
              ),
              SizedBox(width: 8),
              SkeletonBox(width: 40, height: 16),
            ],
          ),
          SizedBox(height: 14),
          Row(
            children: [
              SkeletonBox(width: 70, height: 11),
              Spacer(),
              SkeletonBox(width: 84, height: 30, radius: 10),
            ],
          ),
        ],
      ),
    );
  }
}

/// รายการแจ้งเตือน / ประวัติ (ไอคอนวงกลม + 2 บรรทัด)
class ListTileSkeleton extends StatelessWidget {
  const ListTileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const _SkeletonCard(
      padding: EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(width: 40, height: 40, radius: 20),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 140, height: 13),
                SizedBox(height: 8),
                SkeletonBox(height: 11),
                SizedBox(height: 6),
                SkeletonBox(width: 90, height: 11),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// รายการ skeleton แนวตั้ง (Column) — ใช้ใน body ปกติ
class SkeletonList extends StatelessWidget {
  final Widget item;
  final int count;
  final double spacing;
  final EdgeInsetsGeometry padding;

  const SkeletonList({
    super.key,
    required this.item,
    this.count = 4,
    this.spacing = 10,
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 20),
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: padding,
      child: Shimmer(
        child: Column(
          children: [
            for (var i = 0; i < count; i++) Padding(padding: EdgeInsets.only(bottom: spacing), child: item),
          ],
        ),
      ),
    );
  }
}

/// รายการ skeleton สำหรับใช้ใน CustomScrollView
class SliverSkeletonList extends StatelessWidget {
  final Widget item;
  final int count;
  final double spacing;
  final EdgeInsetsGeometry padding;

  const SliverSkeletonList({
    super.key,
    required this.item,
    this.count = 4,
    this.spacing = 10,
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 20),
  });

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: padding,
      sliver: SliverToBoxAdapter(
        child: Shimmer(
          child: Column(
            children: [
              for (var i = 0; i < count; i++) Padding(padding: EdgeInsets.only(bottom: spacing), child: item),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// หน้าว่าง / หน้า error แบบเดียวกันทั้งแอป
// ============================================================
class StateView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Color? color;
  final String? actionLabel;
  final VoidCallback? onAction;

  const StateView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.color,
    this.actionLabel,
    this.onAction,
  });

  /// หน้า error มาตรฐาน (ไอคอนสีแดง + ปุ่มลองใหม่ถ้ามี onRetry)
  factory StateView.error({
    Key? key,
    required String title,
    String? message,
    String? retryLabel,
    VoidCallback? onRetry,
  }) =>
      StateView(
        key: key,
        icon: Icons.cloud_off_rounded,
        title: title,
        message: message,
        color: AppConstants.errorColor,
        actionLabel: onRetry != null ? (retryLabel ?? 'ลองใหม่') : null,
        onAction: onRetry,
      );

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppConstants.primaryTextOf(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [c.withValues(alpha: 0.16), c.withValues(alpha: 0.06)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Icon(icon, size: 38, color: c),
            )
                .animate()
                .scale(begin: const Offset(0.7, 0.7), duration: 450.ms, curve: Curves.easeOutBack)
                .fadeIn(duration: 300.ms),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, height: 1.4, color: Theme.of(context).hintColor),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ).animate().fadeIn(duration: 300.ms, delay: 80.ms).slideY(begin: 0.06, end: 0),
      ),
    );
  }
}
