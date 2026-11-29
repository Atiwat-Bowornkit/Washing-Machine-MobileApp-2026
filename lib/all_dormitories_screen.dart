import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'animations.dart';
import 'app_provider.dart';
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
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      child: TextField(
        controller: _searchController,
        onChanged: (value) => setState(() => _searchQuery = value.toLowerCase()),
        decoration: InputDecoration(
          hintText: appProvider.translate('ค้นหาหอพัก', 'Search dormitories'),
          hintStyle: TextStyle(color: Theme.of(context).hintColor),
          prefixIcon: Icon(Icons.search_rounded, color: Theme.of(context).hintColor, size: 20),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
        ),
      ),
    );
  }

  Widget _buildDormList(AppProvider appProvider) {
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

        if (widget.currentPosition != null) {
          filteredDorms.sort((a, b) {
            var dataA = a.data() as Map<String, dynamic>;
            var dataB = b.data() as Map<String, dynamic>;
            final locA = DormLocation.fromDoc(dataA);
            final locB = DormLocation.fromDoc(dataB);
            double distA = Geolocator.distanceBetween(
              widget.currentPosition!.latitude, 
              widget.currentPosition!.longitude, 
              locA.lat,
              locA.lng
            );
            double distB = Geolocator.distanceBetween(
              widget.currentPosition!.latitude,
              widget.currentPosition!.longitude,
              locB.lat,
              locB.lng
            );
            return distA.compareTo(distB);
          });
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          itemCount: filteredDorms.length,
          itemBuilder: (context, index) {
            var dormData = filteredDorms[index].data() as Map<String, dynamic>;
            String dormId = filteredDorms[index].id;
            String dormName = dormData['Dormitory_name'] ?? 'Unknown';
            String imageUrl = dormData['Dormitory_image_url'] ?? '';
            final dormLoc = DormLocation.fromDoc(dormData);
            double lat = dormLoc.lat;
            double lng = dormLoc.lng;

            String distanceText = '';
            if (widget.currentPosition != null && lat != 0 && lng != 0) {
              double dist = Geolocator.distanceBetween(widget.currentPosition!.latitude, widget.currentPosition!.longitude, lat, lng);
              distanceText = appProvider.translate(
                'ประมาณ ${(dist / 1000).toStringAsFixed(1)} กม.',
                'About ${(dist / 1000).toStringAsFixed(1)} km'
              );
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: PressableScale(
                pressedScale: 0.98,
                child: Material(
                  color: Theme.of(context).cardColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppConstants.cardRadius),
                    side: BorderSide(color: AppConstants.borderOf(context)),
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
                        Hero(
                          tag: 'dorm_image_$dormId',
                          child: AspectRatio(
                            aspectRatio: 2.2,
                            child: Container(
                              color: Theme.of(context).dividerColor.withValues(alpha: 0.4),
                              child: imageUrl.isNotEmpty
                                  ? CachedNetworkImage(
                                      imageUrl: imageUrl,
                                      fit: BoxFit.cover,
                                      placeholder: (context, url) => const SizedBox.shrink(),
                                      errorWidget: (context, url, error) => Icon(Icons.domain, size: 36, color: Theme.of(context).hintColor),
                                    )
                                  : Icon(Icons.domain, size: 36, color: Theme.of(context).hintColor),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 10, 14),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      dormName,
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (distanceText.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        distanceText,
                                        style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right_rounded, color: Theme.of(context).hintColor.withValues(alpha: 0.6)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ).animate().fadeIn(duration: 400.ms, delay: (index.clamp(0, 8) * 60).ms).slideY(begin: 0.1, end: 0, curve: Curves.easeOutCubic);
          },
        );
      },
    );
  }
}
