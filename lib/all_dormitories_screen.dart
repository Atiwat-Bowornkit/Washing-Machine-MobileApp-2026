import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'app_provider.dart';
import 'constants.dart';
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
        title: Text(
          appProvider.translate('หอพักทั้งหมด', 'All Dormitories'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        centerTitle: true,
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
      padding: const EdgeInsets.fromLTRB(25, 10, 25, 20),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Theme.of(context).brightness == Brightness.dark ? Colors.black26 : Colors.black.withOpacity(0.05),
              blurRadius: 15,
              offset: const Offset(0, 5),
            )
          ],
        ),
        child: TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _searchQuery = value.toLowerCase()),
          decoration: InputDecoration(
            hintText: appProvider.translate('ค้นหาหอพัก...', 'Search dormitories...'),
            hintStyle: TextStyle(color: Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.5)),
            prefixIcon: const Icon(Icons.search_rounded, color: AppConstants.primaryColor),
            suffixIcon: _searchQuery.isNotEmpty 
                ? IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 15),
          ),
        ),
      ),
    );
  }

  Widget _buildDormList(AppProvider appProvider) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection(AppConstants.colDormitory).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        var dorms = snapshot.data?.docs ?? [];
        
        // กรองตามการค้นหา
        var filteredDorms = dorms.where((doc) {
          var name = (doc.data() as Map<String, dynamic>)['Dormitory_name']?.toString().toLowerCase() ?? '';
          return name.contains(_searchQuery);
        }).toList();

        if (filteredDorms.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.search_off_rounded, size: 80, color: Theme.of(context).dividerColor),
                const SizedBox(height: 16),
                Text(
                  appProvider.translate('ไม่พบหอพักที่คุณค้นหา', 'No dormitories found'),
                  style: TextStyle(color: Theme.of(context).textTheme.bodySmall?.color, fontSize: 16),
                ),
              ],
            ),
          );
        }

        // เรียงตามระยะทางถ้ามีข้อมูลตำแหน่ง
        if (widget.currentPosition != null) {
          filteredDorms.sort((a, b) {
            var dataA = a.data() as Map<String, dynamic>;
            var dataB = b.data() as Map<String, dynamic>;
            double distA = Geolocator.distanceBetween(
              widget.currentPosition!.latitude, 
              widget.currentPosition!.longitude, 
              double.tryParse(dataA['Dormitory_lat']?.toString() ?? '0') ?? 0, 
              double.tryParse(dataA['Dormitory_lng']?.toString() ?? '0') ?? 0
            );
            double distB = Geolocator.distanceBetween(
              widget.currentPosition!.latitude, 
              widget.currentPosition!.longitude, 
              double.tryParse(dataB['Dormitory_lat']?.toString() ?? '0') ?? 0, 
              double.tryParse(dataB['Dormitory_lng']?.toString() ?? '0') ?? 0
            );
            return distA.compareTo(distB);
          });
        }

        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 25),
          itemCount: filteredDorms.length,
          itemBuilder: (context, index) {
            var dormData = filteredDorms[index].data() as Map<String, dynamic>;
            String dormId = filteredDorms[index].id;
            String dormName = dormData['Dormitory_name'] ?? 'Unknown';
            String imageUrl = dormData['Dormitory_image_url'] ?? '';
            double lat = double.tryParse(dormData['Dormitory_lat']?.toString() ?? '0') ?? 0;
            double lng = double.tryParse(dormData['Dormitory_lng']?.toString() ?? '0') ?? 0;

            String distanceText = '';
            if (widget.currentPosition != null && lat != 0 && lng != 0) {
              double dist = Geolocator.distanceBetween(widget.currentPosition!.latitude, widget.currentPosition!.longitude, lat, lng);
              distanceText = appProvider.translate(
                'ประมาณ ${(dist / 1000).toStringAsFixed(1)} กม.',
                'About ${(dist / 1000).toStringAsFixed(1)} km'
              );
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: InkWell(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => DormitoryDetailScreen(
                    dormName: dormName,
                    dormId: dormId,
                    lat: lat,
                    lng: lng,
                    imageUrl: imageUrl,
                  ))
                ),
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Theme.of(context).brightness == Brightness.dark ? Colors.black45 : Colors.black.withOpacity(0.03),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      )
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Hero(
                        tag: 'dorm_image_$dormId',
                        child: ClipRRect(
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                          child: Container(
                            height: 160,
                            width: double.infinity,
                            color: Theme.of(context).dividerColor.withOpacity(0.1),
                            child: imageUrl.isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: imageUrl,
                                    fit: BoxFit.cover,
                                    placeholder: (context, url) => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                                    errorWidget: (context, url, error) => Icon(Icons.domain, size: 50, color: Theme.of(context).iconTheme.color?.withOpacity(0.5)),
                                  )
                                : Icon(Icons.domain, size: 50, color: Theme.of(context).iconTheme.color?.withOpacity(0.5)),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    dormName,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, letterSpacing: -0.5),
                                  ),
                                  if (distanceText.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        const Icon(Icons.location_on_rounded, size: 14, color: AppConstants.primaryColor),
                                        const SizedBox(width: 4),
                                        Text(
                                          distanceText,
                                          style: TextStyle(color: Theme.of(context).textTheme.bodySmall?.color, fontSize: 13, fontWeight: FontWeight.w500),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppConstants.primaryColor.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.arrow_forward_ios_rounded, color: AppConstants.primaryColor, size: 16),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
