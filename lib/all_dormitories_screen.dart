import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'animations.dart';
import 'app_provider.dart';
import 'app_buttons.dart';
import 'app_tokens.dart';
import 'constants.dart';
import 'ui_kit.dart';
import 'dorm_location.dart';
import 'dormitory_detail_screen.dart';

class AllDormitoriesScreen extends StatefulWidget {
  final Position? currentPosition;

  const AllDormitoriesScreen({super.key, this.currentPosition});

  @override
  State<AllDormitoriesScreen> createState() => _AllDormitoriesScreenState();
}

class _AllDormitoriesScreenState extends State<AllDormitoriesScreen> {
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Scaffold(
      backgroundColor: context.sak.background,
      appBar: AppBar(
        leadingWidth: 64,
        leading: Padding(
          padding: const EdgeInsets.only(left: AppSpace.lg),
          child: Center(
            child: RoundIconButton(
              icon: Icons.chevron_left_rounded,
              tooltip: appProvider.translate('ย้อนกลับ', 'Back'),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ),
        title: Text(appProvider.translate('หอพักทั้งหมด', 'All Dormitories')),
      ),
      body: Column(
        children: [
          _buildSearchBar(appProvider),
          Expanded(child: _buildDormList(appProvider)),
        ],
      ),
    );
  }

  Widget _buildSearchBar(AppProvider appProvider) {
    final tk = context.sak;
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpace.gutterOf(context), AppSpace.sm, AppSpace.gutterOf(context), AppSpace.md),
      child: Container(
        decoration: BoxDecoration(
          color: tk.surface,
          borderRadius: BorderRadius.circular(AppRadius.tab),
          border: tk.isDark ? Border.all(color: tk.divider) : null,
          boxShadow: AppShadow.cardOf(context),
        ),
        child: TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _searchQuery = value.trim().toLowerCase()),
          style: TextStyle(color: tk.ink),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: appProvider.translate('ค้นหาชื่อหอพัก', 'Search dormitories'),
            hintStyle: TextStyle(color: tk.text3),
            prefixIcon: Icon(Icons.search_rounded, color: tk.primaryText, size: 22),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    tooltip: appProvider.translate('ล้าง', 'Clear'),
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
            contentPadding: const EdgeInsets.symmetric(vertical: 16),
          ),
        ),
      ),
    );
  }

  Widget _buildDormList(AppProvider appProvider) {
    final tk = context.sak;
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection(AppConstants.colDormitory).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return StateView.error(
            title: appProvider.translate('โหลดข้อมูลหอพักไม่สำเร็จ', 'Could not load dormitories'),
            message: appProvider.translate('ตรวจสอบอินเทอร์เน็ตแล้วลองใหม่อีกครั้ง', 'Check your connection and try again'),
            retryLabel: appProvider.translate('ลองใหม่', 'Retry'),
            onRetry: () => setState(() {}),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SkeletonList(item: DormCardSkeleton(), count: 3, spacing: 12);
        }

        var dorms = snapshot.data?.docs ?? [];

        // กรองตามการค้นหา
        var filteredDorms = dorms.where((doc) {
          var name = (doc.data() as Map<String, dynamic>)['Dormitory_name']?.toString().toLowerCase() ?? '';
          return name.contains(_searchQuery);
        }).toList();

        if (filteredDorms.isEmpty) {
          return _searchQuery.isNotEmpty
              ? StateView(
                  icon: Icons.search_off_rounded,
                  title: appProvider.translate('ไม่พบหอพักที่คุณค้นหา', 'No dormitories found'),
                  message: appProvider.translate('ลองค้นหาด้วยชื่ออื่นอีกครั้ง', 'Try a different name'),
                )
              : StateView(
                  icon: Icons.domain_disabled_rounded,
                  title: appProvider.translate('ยังไม่มีหอพักในระบบ', 'No dormitories yet'),
                  message: appProvider.translate('หอพักที่เปิดให้บริการจะแสดงที่นี่', 'Dormitories using the service will appear here'),
                );
        }

        final hasPosition = widget.currentPosition != null;
        if (hasPosition) {
          double distanceTo(QueryDocumentSnapshot doc) {
            final loc = DormLocation.fromDoc(doc.data() as Map<String, dynamic>);
            return Geolocator.distanceBetween(
              widget.currentPosition!.latitude,
              widget.currentPosition!.longitude,
              loc.lat,
              loc.lng,
            );
          }

          filteredDorms.sort((a, b) => distanceTo(a).compareTo(distanceTo(b)));
        }

        return ListView.builder(
          padding: EdgeInsets.fromLTRB(AppSpace.gutterOf(context), 0, AppSpace.gutterOf(context), AppSpace.xxl),
          // +1 = หัวรายการ (จำนวนผลลัพธ์)
          itemCount: filteredDorms.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.xs, 0, AppSpace.xs, AppSpace.md),
                child: Text(
                  hasPosition
                      ? appProvider.translate(
                          '${filteredDorms.length} หอพัก · เรียงจากใกล้ที่สุด', '${filteredDorms.length} dormitories · nearest first')
                      : appProvider.translate('${filteredDorms.length} หอพัก', '${filteredDorms.length} dormitories'),
                  style: AppText.caption.copyWith(color: tk.text2),
                ),
              );
            }

            final i = index - 1;
            var dormData = filteredDorms[i].data() as Map<String, dynamic>;
            String dormId = filteredDorms[i].id;
            String dormName = dormData['Dormitory_name'] ?? 'Unknown';
            String imageUrl = dormData['Dormitory_image_url'] ?? '';
            final dormLoc = DormLocation.fromDoc(dormData);
            double lat = dormLoc.lat;
            double lng = dormLoc.lng;

            String distanceText = '';
            if (hasPosition && lat != 0 && lng != 0) {
              double dist = Geolocator.distanceBetween(widget.currentPosition!.latitude, widget.currentPosition!.longitude, lat, lng);
              distanceText = appProvider.translate(
                '${(dist / 1000).toStringAsFixed(1)} กม.',
                '${(dist / 1000).toStringAsFixed(1)} km',
              );
            }
            final isNearest = i == 0 && hasPosition && _searchQuery.isEmpty && distanceText.isNotEmpty;

            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.md),
              child: PressableScale(
                pressedScale: 0.98,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    boxShadow: AppShadow.cardOf(context),
                  ),
                  child: Material(
                    color: tk.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      side: tk.isDark ? BorderSide(color: tk.divider) : BorderSide.none,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.push(
                        context,
                        smoothRoute(DormitoryDetailScreen(
                          dormName: dormName,
                          dormId: dormId,
                          lat: lat,
                          lng: lng,
                          imageUrl: imageUrl,
                        )),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Stack(
                            children: [
                              Hero(
                                tag: 'dorm_image_$dormId',
                                child: AspectRatio(
                                  aspectRatio: 3.4,
                                  child: Container(
                                    width: double.infinity,
                                    color: tk.soft,
                                    child: imageUrl.isNotEmpty
                                        ? CachedNetworkImage(
                                            imageUrl: imageUrl,
                                            fit: BoxFit.cover,
                                            placeholder: (context, url) => const SizedBox.shrink(),
                                            errorWidget: (context, url, error) => Icon(Icons.domain_rounded, size: 40, color: tk.primaryText),
                                          )
                                        : Icon(Icons.domain_rounded, size: 40, color: tk.primaryText),
                                  ),
                                ),
                              ),
                              // ไล่สีจางด้านบน ให้ป้ายอ่านออกบนรูปทุกแบบ
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.center,
                                        colors: [Colors.black.withValues(alpha: 0.28), Colors.transparent],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (distanceText.isNotEmpty)
                                Positioned(
                                  top: AppSpace.md,
                                  left: AppSpace.md,
                                  child: _OverlayChip(icon: Icons.near_me_rounded, label: distanceText),
                                ),
                              if (isNearest)
                                Positioned(
                                  top: AppSpace.md,
                                  right: AppSpace.md,
                                  child: _OverlayChip(
                                    icon: Icons.bolt_rounded,
                                    label: appProvider.translate('ใกล้ที่สุด', 'Nearest'),
                                    filled: true,
                                  ),
                                ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.sm, AppSpace.md, AppSpace.sm),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        dormName,
                                        style: AppText.title.copyWith(color: tk.ink),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppSpace.sm),
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(shape: BoxShape.circle, color: tk.soft),
                                  child: Icon(Icons.arrow_forward_rounded, size: 16, color: tk.onSoft),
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
            ).animate().fadeIn(duration: 400.ms, delay: (i.clamp(0, 8) * 60).ms).slideY(begin: 0.1, end: 0, curve: Curves.easeOutCubic);
          },
        );
      },
    );
  }
}

/// ป้ายลอยบนรูปหอพัก (ระยะทาง / ใกล้ที่สุด)
class _OverlayChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool filled; // true = พื้นกรมท่า ตัวอักษรขาว, false = พื้นขาว ตัวอักษรเข้ม
  const _OverlayChip({required this.icon, required this.label, this.filled = false});

  @override
  Widget build(BuildContext context) {
    final bg = filled ? AppColors.primary : Colors.white;
    final fg = filled ? Colors.white : AppColors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(label, style: AppText.small.copyWith(color: fg, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
