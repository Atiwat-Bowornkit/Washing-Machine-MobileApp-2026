import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'animations.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'constants.dart';
import 'dorm_status.dart';
import 'hero_kit.dart';
import 'sak_art.dart';
import 'ui_kit.dart';
import 'dorm_location.dart';
import 'dormitory_detail_screen.dart';

enum _Sort { nearest, freeFirst, used }

/// 10 · หอพักทั้งหมด (และ "หอพักที่บันทึก" เมื่อ savedOnly = true)
class AllDormitoriesScreen extends StatefulWidget {
  final Position? currentPosition;
  final bool savedOnly;

  const AllDormitoriesScreen({super.key, this.currentPosition, this.savedOnly = false});

  @override
  State<AllDormitoriesScreen> createState() => _AllDormitoriesScreenState();
}

class _AllDormitoriesScreenState extends State<AllDormitoriesScreen> {
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  _Sort _sort = _Sort.nearest;
  int _retry = 0;

  late final Stream<Map<String, List<Map<String, dynamic>>>> _washers = DormStatusService.watchWashersByDorm();
  late final Stream<Set<String>> _saved = _uid == null ? Stream.value(const <String>{}) : SavedDormsService.watch(_uid);
  late final Stream<MyUsage> _usage = _uid == null ? Stream.value(const MyUsage([])) : MyUsage.watch(_uid);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Provider.of<AppProvider>(context);
    return HeroPage(
      heroHeight: 214,
      overlap: 22,
      hero: Column(
        children: [
          HeroTopBar(
            leading: HeroIconButton.back(context),
            title: widget.savedOnly ? t.translate('หอพักที่บันทึก', 'Saved dormitories') : t.translate('หอพักทั้งหมด', 'All dormitories'),
          ),
          const SizedBox(height: 16),
          _buildSearchField(t),
        ],
      ),
      children: [
        _buildSortChips(t),
        _buildList(t),
      ],
    );
  }

  Widget _buildSearchField(AppProvider t) {
    final tk = context.sak;
    return Container(
      height: 48,
      decoration: BoxDecoration(color: tk.surface, borderRadius: BorderRadius.circular(14)),
      child: TextField(
        controller: _searchController,
        onChanged: (value) => setState(() => _searchQuery = value.trim().toLowerCase()),
        style: TextStyle(color: tk.ink),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: t.translate('ค้นหาชื่อหอพัก', 'Search dormitories'),
          hintStyle: TextStyle(color: tk.text3, fontSize: 15),
          prefixIcon: Icon(Icons.search_rounded, color: tk.text2, size: 20),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  tooltip: t.translate('ล้าง', 'Clear'),
                  icon: Icon(Icons.close_rounded, size: 18, color: tk.text3),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }

  Widget _buildSortChips(AppProvider t) {
    final tk = context.sak;
    Widget chip(_Sort s, String label) {
      final selected = _sort == s;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Semantics(
          selected: selected,
          button: true,
          child: Material(
            color: selected ? tk.ink : tk.surface,
            shape: const StadiumBorder(),
            elevation: 0,
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => setState(() => _sort = s),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: tk.isDark || selected
                    ? null
                    : BoxDecoration(borderRadius: BorderRadius.circular(AppRadius.chip), boxShadow: AppShadow.card),
                child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: selected ? tk.surface : tk.ink)),
              ),
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(children: [
        chip(_Sort.nearest, t.translate('ใกล้ที่สุด', 'Nearest')),
        chip(_Sort.freeFirst, t.translate('ว่างก่อน', 'Free first')),
        chip(_Sort.used, t.translate('ที่เคยใช้', 'Used before')),
      ]),
    );
  }

  Widget _buildList(AppProvider t) {
    final tk = context.sak;
    return StreamBuilder<QuerySnapshot>(
      key: ValueKey(_retry),
      stream: FirebaseFirestore.instance.collection(AppConstants.colDormitory).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.only(top: 40),
            child: StateView.error(
              title: t.translate('โหลดข้อมูลหอพักไม่สำเร็จ', 'Could not load dormitories'),
              message: t.translate('ตรวจสอบอินเทอร์เน็ตแล้วลองใหม่อีกครั้ง', 'Check your connection and try again'),
              retryLabel: t.translate('ลองใหม่', 'Retry'),
              onRetry: () => setState(() => _retry++),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(children: [DormRowSkeleton(), SizedBox(height: 10), DormRowSkeleton(), SizedBox(height: 10), DormRowSkeleton()]),
          );
        }
        final dorms = snapshot.data?.docs ?? [];
        return StreamBuilder<Map<String, List<Map<String, dynamic>>>>(
          stream: _washers,
          builder: (context, wSnap) {
            final byDorm = wSnap.data ?? const {};
            return StreamBuilder<Set<String>>(
              stream: _saved,
              builder: (context, sSnap) {
                final saved = sSnap.data ?? const <String>{};
                return StreamBuilder<MyUsage>(
                  stream: _usage,
                  builder: (context, uSnap) {
                    final usage = uSnap.data ?? const MyUsage([]);
                    return _buildRows(t, tk, dorms, byDorm, saved, usage);
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildRows(
    AppProvider t,
    SakTokens tk,
    List<QueryDocumentSnapshot> dorms,
    Map<String, List<Map<String, dynamic>>> byDorm,
    Set<String> saved,
    MyUsage usage,
  ) {
    final now = DateTime.now();
    final pos = widget.currentPosition;

    var rows = dorms.where((doc) {
      if (widget.savedOnly && !saved.contains(doc.id)) return false;
      final name = (doc.data() as Map<String, dynamic>)['Dormitory_name']?.toString().toLowerCase() ?? '';
      return name.contains(_searchQuery);
    }).map((doc) {
      final data = doc.data() as Map<String, dynamic>;
      final loc = DormLocation.fromDoc(data);
      double? dist;
      if (pos != null && loc.lat != 0 && loc.lng != 0) {
        dist = Geolocator.distanceBetween(pos.latitude, pos.longitude, loc.lat, loc.lng);
      }
      return _Row(
        id: doc.id,
        data: data,
        lat: loc.lat,
        lng: loc.lng,
        distance: dist,
        avail: DormAvailability.compute(byDorm[doc.id] ?? const [], now),
      );
    }).toList();

    if (rows.isEmpty) {
      final Widget empty;
      if (_searchQuery.isNotEmpty) {
        empty = StateView(
          icon: Icons.search_off_rounded,
          title: t.translate('ไม่พบหอพักที่คุณค้นหา', 'No dormitories found'),
          message: t.translate('ลองค้นหาด้วยชื่ออื่นอีกครั้ง', 'Try a different name'),
        );
      } else if (widget.savedOnly) {
        empty = StateView(
          icon: Icons.star_border_rounded,
          title: t.translate('ยังไม่มีหอพักที่บันทึก', 'No saved dormitories yet'),
          message: t.translate('แตะดาวในหน้ารายละเอียดหอพักเพื่อบันทึก', 'Tap the star on a dormitory page to save it'),
        );
      } else {
        empty = StateView(
          icon: Icons.domain_disabled_rounded,
          title: t.translate('ยังไม่มีหอพักในระบบ', 'No dormitories yet'),
          message: t.translate('หอพักที่เปิดให้บริการจะแสดงที่นี่', 'Dormitories using the service will appear here'),
        );
      }
      return Padding(padding: const EdgeInsets.only(top: 32), child: empty);
    }

    // เรียงลำดับ
    int byDistance(_Row a, _Row b) => (a.distance ?? double.infinity).compareTo(b.distance ?? double.infinity);
    switch (_sort) {
      case _Sort.nearest:
        rows.sort(byDistance);
      case _Sort.freeFirst:
        rows.sort((a, b) {
          final f = b.avail.free.compareTo(a.avail.free);
          if (f != 0) return f;
          final ea = a.avail.earliestStart ?? DateTime(2100);
          final eb = b.avail.earliestStart ?? DateTime(2100);
          final e = ea.compareTo(eb);
          return e != 0 ? e : byDistance(a, b);
        });
      case _Sort.used:
        final usedWashers = usage.washerIds;
        int usedCount(_Row r) => (byDorm[r.id] ?? const []).where((w) => usedWashers.contains(w['id'])).length;
        rows.sort((a, b) {
          final u = usedCount(b).compareTo(usedCount(a));
          return u != 0 ? u : byDistance(a, b);
        });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          child: Text(t.translate('${rows.length} หอพัก', '${rows.length} dormitories'),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tk.text2)),
        ),
        for (var i = 0; i < rows.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _DormCard(row: rows[i], saved: saved.contains(rows[i].id), t: t, now: now),
          ).animate().fadeIn(duration: 300.ms, delay: (i.clamp(0, 8) * 50).ms),
      ],
    );
  }
}

class _Row {
  final String id;
  final Map<String, dynamic> data;
  final double lat;
  final double lng;
  final double? distance;
  final DormAvailability avail;
  const _Row({required this.id, required this.data, required this.lat, required this.lng, required this.distance, required this.avail});
}

class _DormCard extends StatelessWidget {
  final _Row row;
  final bool saved;
  final AppProvider t;
  final DateTime now;
  const _DormCard({required this.row, required this.saved, required this.t, required this.now});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final name = (row.data['Dormitory_name'] as String?) ?? t.translate('ไม่ระบุ', 'Unknown');
    final imageUrl = (row.data['Dormitory_image_url'] as String?) ?? '';
    final a = row.avail;

    final parts = <String>[];
    if (row.distance != null) {
      final km = (row.distance! / 1000).toStringAsFixed(1);
      parts.add(t.translate('$km กม.', '$km km'));
    }
    final String state;
    final Color stateColor;
    if (a.total == 0) {
      parts.add(t.translate('ยังไม่มีเครื่อง', 'No machines yet'));
      state = t.translate('ไม่มี', 'None');
      stateColor = tk.text2;
    } else if (a.allClosed) {
      parts.add(t.translate('ปิดปรับปรุง', 'Under maintenance'));
      state = t.translate('ปิด', 'Closed');
      stateColor = tk.text2;
    } else if (a.free > 0) {
      parts.add(t.translate('ซักได้ทันที', 'Wash now'));
      state = t.translate('ว่าง', 'Free');
      stateColor = tk.isDark ? tk.tone(StatusTone.free).foreground : AppColors.success;
    } else {
      if (a.earliestStart != null) {
        parts.add(t.translate('ซักได้เร็วสุด ~${thaiTime(a.earliestStart!, t)}', 'Earliest ~${thaiTime(a.earliestStart!, t)}'));
      }
      state = t.translate('เต็ม', 'Full');
      stateColor = tk.text2;
    }

    return SoftCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      onTap: () => Navigator.push(
        context,
        smoothRoute(DormitoryDetailScreen(dormName: name, dormId: row.id, lat: row.lat, lng: row.lng, imageUrl: imageUrl)),
      ),
      child: Row(
        children: [
          Hero(
            tag: 'dorm_image_${row.id}',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 44,
                height: 44,
                color: tk.soft,
                alignment: Alignment.center,
                child: imageUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: imageUrl,
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => SakArt.building(size: 34),
                      )
                    : SakArt.building(size: 34),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(name,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: tk.ink)),
                    ),
                    if (saved) ...[const SizedBox(width: 6), SakArt.star(size: 16, semanticLabel: t.translate('บันทึกไว้', 'Saved'))],
                  ],
                ),
                const SizedBox(height: 2),
                Text(parts.join(' · '),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: tk.text2)),
                if (a.slots.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  WasherSlotBar(slots: a.slots),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            label: t.translate('${a.free} จาก ${a.total} เครื่อง $state', '${a.free} of ${a.total} machines $state'),
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: '${a.free}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: stateColor)),
                      TextSpan(text: '/${a.total}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.text2)),
                    ]),
                    style: const TextStyle(fontFeatures: AppText.tabular),
                  ),
                  Text(state, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: stateColor)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// แถบจุดสถานะเครื่อง (ว่าง เขียว · ซัก ฟ้า · พัก/รอคิว เหลือง · ปิด เทา)
class WasherSlotBar extends StatelessWidget {
  final List<WasherSlot> slots;
  const WasherSlotBar({super.key, required this.slots});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    Color c(WasherSlot s) => switch (s) {
          WasherSlot.free => tk.isDark ? tk.tone(StatusTone.free).foreground : AppColors.success,
          WasherSlot.busy => tk.primaryText,
          WasherSlot.resting => AppColors.warm,
          WasherSlot.off => tk.ring,
        };
    return ExcludeSemantics(
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final s in slots.take(12))
            Container(width: 22, height: 6, decoration: BoxDecoration(color: c(s), borderRadius: BorderRadius.circular(AppRadius.chip))),
        ],
      ),
    );
  }
}
