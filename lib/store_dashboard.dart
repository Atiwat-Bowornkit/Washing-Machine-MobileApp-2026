import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'laundry_weight_visualizer.dart';
import 'machine_status_card.dart';

/// A single machine as reported by the store backend.
@immutable
class MachineData {
  const MachineData({
    required this.id,
    required this.status,
    this.weight = 0,
    this.timeRemaining = 0,
    this.maxCapacity = 10,
  });

  factory MachineData.fromJson(Map<String, dynamic> json) => MachineData(
    id: json['id'].toString(),
    status: MachineStatus.fromString(json['status'] as String?),
    weight: (json['weight'] as num?)?.toDouble() ?? 0,
    timeRemaining: (json['timeRemaining'] as num?)?.toInt() ?? 0,
    maxCapacity: (json['maxCapacity'] as num?)?.toDouble() ?? 10,
  );

  final String id;
  final MachineStatus status;

  /// Load-cell reading in kg.
  final double weight;

  /// Minutes left in the current cycle.
  final int timeRemaining;
  final double maxCapacity;

  LoadLevel get loadLevel =>
      LaundryWeightVisualizer.levelFor(weight, maxCapacity);
}

/// Loads the machines to display. Replace with a Firestore / REST call.
typedef MachineLoader = Future<List<MachineData>> Function();

/// Ten sample machines (three available) used until the backend is wired up.
const List<MachineData> mockMachines = [
  MachineData(id: 'A-01', status: MachineStatus.available),
  MachineData(
    id: 'A-02',
    status: MachineStatus.washing,
    weight: 6.5,
    timeRemaining: 25,
  ),
  MachineData(id: 'A-03', status: MachineStatus.finished, weight: 5.2),
  MachineData(id: 'A-04', status: MachineStatus.available),
  MachineData(
    id: 'A-05',
    status: MachineStatus.washing,
    weight: 9.4,
    timeRemaining: 8,
  ),
  MachineData(id: 'A-06', status: MachineStatus.maintenance),
  MachineData(id: 'A-07', status: MachineStatus.available),
  MachineData(
    id: 'A-08',
    status: MachineStatus.washing,
    weight: 3.1,
    timeRemaining: 42,
  ),
  MachineData(id: 'A-09', status: MachineStatus.finished, weight: 7.8),
  MachineData(
    id: 'A-10',
    status: MachineStatus.washing,
    weight: 5.0,
    timeRemaining: 61,
  ),
];

/// Mock "fetch": resolves the sample data after a short network-like delay.
Future<List<MachineData>> fetchMockMachines() async {
  await Future<void>.delayed(const Duration(milliseconds: 700));
  return mockMachines;
}

/// Overview of every machine in a store.
///
/// * Header with the availability summary (`ว่าง 3/10 เครื่อง`).
/// * Switch between a rich **card view** and a dense **compact view**.
/// * Responsive grid: 2 columns below 600 px, 4 columns above.
/// * Grid items animate in with a staggered fade / slide when data first
///   loads (skipped when the platform requests reduced motion).
/// * Pull to refresh, loading and error states; tapping a machine opens a
///   detail sheet with the [LaundryWeightVisualizer].
class StoreDashboard extends StatefulWidget {
  const StoreDashboard({
    super.key,
    this.loadMachines = fetchMockMachines,
    this.title = 'ร้านซักผ้า',
  });

  final MachineLoader loadMachines;
  final String title;

  static const double tabletBreakpoint = 600;
  static const double maxContentWidth = 1100;

  @override
  State<StoreDashboard> createState() => _StoreDashboardState();
}

class _StoreDashboardState extends State<StoreDashboard>
    with SingleTickerProviderStateMixin {
  static const _stagger = Duration(milliseconds: 70);
  static const _itemDuration = Duration(milliseconds: 450);
  static const _maxStaggered = 12;

  late final AnimationController _entry;
  List<MachineData> _machines = const [];
  bool _loading = true;
  Object? _error;
  bool _compact = false;

  @override
  void initState() {
    super.initState();
    _entry = AnimationController(vsync: this);
    _load();
  }

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await widget.loadMachines();
      if (!mounted) return;
      final firstLoad = _machines.isEmpty;
      setState(() {
        _machines = data;
        _loading = false;
        _error = null;
      });
      if (firstLoad) _playEntry(data.length);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  void _playEntry(int count) {
    final steps = math.min(count, _maxStaggered);
    _entry.duration = _stagger * math.max(steps - 1, 0) + _itemDuration;
    if (MediaQuery.disableAnimationsOf(context)) {
      _entry.value = 1;
    } else {
      _entry.forward(from: 0);
    }
  }

  Animation<double> _itemAnimation(int index) {
    final total = _entry.duration!.inMicroseconds;
    final start =
        (_stagger * math.min(index, _maxStaggered - 1)).inMicroseconds;
    final end = start + _itemDuration.inMicroseconds;
    return _entry.drive(
      CurveTween(
        curve: Interval(
          start / total,
          math.min(end / total, 1),
          curve: Curves.easeOutCubic,
        ),
      ),
    );
  }

  void _openDetails(MachineData m) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _MachineDetailSheet(machine: m),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final columns = width < StoreDashboard.tabletBreakpoint ? 2 : 4;
          final hPad = math.max(
            16.0,
            (width - StoreDashboard.maxContentWidth) / 2,
          );
          final tileWidth = (width - 2 * hPad - _gap * (columns - 1)) / columns;

          return RefreshIndicator(
            onRefresh: () => _load(showSpinner: false),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 12),
                  sliver: SliverToBoxAdapter(
                    child: _Header(
                      machines: _machines,
                      compact: _compact,
                      onCompactChanged: (v) => setState(() => _compact = v),
                    ),
                  ),
                ),
                if (_loading && _machines.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null && _machines.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _ErrorState(onRetry: _load),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 24),
                    sliver: SliverList.builder(
                      itemCount: (_machines.length / columns).ceil(),
                      itemBuilder: (context, row) =>
                          _buildRow(row, columns, tileWidth),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  static const _gap = 12.0;

  Widget _buildRow(int row, int columns, double tileWidth) {
    const gap = _gap;
    final cells = <Widget>[];
    for (var c = 0; c < columns; c++) {
      final index = row * columns + c;
      if (c > 0) cells.add(const SizedBox(width: gap));
      cells.add(
        Expanded(
          child: index < _machines.length
              ? _EntryAnimation(
                  animation: _itemAnimation(index),
                  child: _MachineTile(
                    key: ValueKey(_machines[index].id),
                    machine: _machines[index],
                    compact: _compact,
                    narrow: tileWidth < MachineStatusCard.compactBreakpoint,
                    onTap: () => _openDetails(_machines[index]),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: gap),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: cells,
        ),
      ),
    );
  }
}

class _EntryAnimation extends StatelessWidget {
  const _EntryAnimation({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.18),
          end: Offset.zero,
        ).animate(animation),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1).animate(animation),
          child: child,
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.machines,
    required this.compact,
    required this.onCompactChanged,
  });

  final List<MachineData> machines;
  final bool compact;
  final ValueChanged<bool> onCompactChanged;

  int _count(MachineStatus s) => machines.where((m) => m.status == s).length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final available = _count(MachineStatus.available);
    final total = machines.length;
    final summary = 'ว่าง $available/$total เครื่อง';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          header: true,
          label: summary,
          child: ExcludeSemantics(
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? const [Color(0xFF12322A), Color(0xFF14294A)]
                      : const [Color(0xFFDDF7EA), Color(0xFFDCEBFF)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.07),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    summary,
                    style: (theme.textTheme.headlineSmall ?? const TextStyle())
                        .copyWith(
                          fontWeight: FontWeight.w800,
                          color: isDark
                              ? const Color(0xFFD1FAE5)
                              : const Color(0xFF0B3D2E),
                        ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in const [
                        MachineStatus.washing,
                        MachineStatus.finished,
                        MachineStatus.maintenance,
                      ])
                        _CountChip(status: s, count: _count(s), isDark: isDark),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _ViewToggle(compact: compact, onChanged: onCompactChanged),
      ],
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({
    required this.status,
    required this.count,
    required this.isDark,
  });

  final MachineStatus status;
  final int count;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final style = MachineStatusStyle.of(status, isDark: isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: style.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 16, color: style.foreground),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '${style.badge} $count',
              style: TextStyle(
                color: style.foreground,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.compact, required this.onChanged});

  final bool compact;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget label(IconData icon, String text, bool selected, bool value) {
      final color = selected
          ? scheme.primary
          : scheme.onSurface.withValues(alpha: 0.6);
      return Flexible(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onChanged(value),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    text,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          label(Icons.view_agenda_rounded, 'มุมมองการ์ด', !compact, false),
          const SizedBox(width: 8),
          MergeSemantics(
            child: Semantics(
              label: 'สลับเป็นมุมมองกะทัดรัด',
              child: Switch(value: compact, onChanged: onChanged),
            ),
          ),
          const SizedBox(width: 8),
          label(Icons.grid_view_rounded, 'มุมมองกะทัดรัด', compact, true),
        ],
      ),
    );
  }
}

class _MachineTile extends StatelessWidget {
  const _MachineTile({
    super.key,
    required this.machine,
    required this.compact,
    required this.narrow,
    required this.onTap,
  });

  final MachineData machine;
  final bool compact;
  final bool narrow;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.passthrough, children: [...previous, ?current]),
      child: compact
          ? _CompactTile(
              key: const ValueKey('compact'),
              machine: machine,
              onTap: onTap,
            )
          : _CardTile(
              key: const ValueKey('card'),
              machine: machine,
              narrow: narrow,
              onTap: onTap,
            ),
    );
  }
}

class _CardTile extends StatelessWidget {
  const _CardTile({
    super.key,
    required this.machine,
    required this.narrow,
    required this.onTap,
  });

  final MachineData machine;
  final bool narrow;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: MachineStatusCard(
            machineId: machine.id,
            status: machine.status,
            timeRemaining: machine.timeRemaining,
            compact: narrow,
            onTap: onTap,
          ),
        ),
        const SizedBox(height: 8),
        _WeightStrip(machine: machine),
      ],
    );
  }
}

class _WeightStrip extends StatelessWidget {
  const _WeightStrip({required this.machine});

  final MachineData machine;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final ratio = LaundryWeightVisualizer.ratioOf(
      machine.weight,
      machine.maxCapacity,
    ).clamp(0.0, 1.0);
    final text =
        '${machine.weight.toStringAsFixed(1)} / '
        '${machine.maxCapacity.toStringAsFixed(1)} กก.';

    return Semantics(
      label: 'น้ำหนักผ้า $text',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: ratio),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) => LinearProgressIndicator(
                    value: value,
                    minHeight: 6,
                    backgroundColor: onSurface.withValues(alpha: 0.1),
                    color: machine.loadLevel.accent,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                text,
                style: TextStyle(
                  fontSize: 12,
                  color: onSurface.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactTile extends StatelessWidget {
  const _CompactTile({super.key, required this.machine, required this.onTap});

  final MachineData machine;
  final VoidCallback onTap;

  String get _short {
    switch (machine.status) {
      case MachineStatus.available:
        return 'ว่าง';
      case MachineStatus.washing:
        return MachineStatusCard.formatDuration(machine.timeRemaining);
      case MachineStatus.finished:
        return 'ซักเสร็จ';
      case MachineStatus.maintenance:
        return 'ปรับปรุง';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final style = MachineStatusStyle.of(machine.status, isDark: isDark);
    final radius = BorderRadius.circular(16);

    return Semantics(
      container: true,
      button: true,
      onTap: onTap,
      label: 'เครื่องซักผ้า ${machine.id}, ${style.badge}, $_short',
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: style.background,
            borderRadius: radius,
            border: Border.all(color: style.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: style.iconBackground,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        style.icon,
                        size: 20,
                        color: style.foreground,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            machine.id,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: style.foreground,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            _short,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: style.foreground,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MachineDetailSheet extends StatelessWidget {
  const _MachineDetailSheet({required this.machine});

  final MachineData machine;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MachineStatusCard(
                  machineId: machine.id,
                  status: machine.status,
                  timeRemaining: machine.timeRemaining,
                ),
                const SizedBox(height: 20),
                LaundryWeightVisualizer(
                  currentWeight: machine.weight,
                  maxCapacity: machine.maxCapacity,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 48),
            const SizedBox(height: 12),
            const Text('โหลดข้อมูลเครื่องซักผ้าไม่สำเร็จ'),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('ลองอีกครั้ง'),
            ),
          ],
        ),
      ),
    );
  }
}
