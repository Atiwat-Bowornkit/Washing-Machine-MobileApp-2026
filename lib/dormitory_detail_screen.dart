import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'wash_screen.dart';
import 'constants.dart';
import 'app_provider.dart';

class DormitoryDetailScreen extends StatelessWidget {
  final String dormName;
  final String dormId;
  final double lat;
  final double lng;
  final String imageUrl;

  const DormitoryDetailScreen({
    super.key,
    required this.dormName,
    required this.dormId,
    required this.lat,
    required this.lng,
    this.imageUrl = '',
  });

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: CustomScrollView(
        slivers: [
          _buildAppBar(context),
          _buildWasherList(appProvider),
        ],
      ),
    );
  }

  Widget _buildAppBar(BuildContext context) {
    return SliverAppBar(
      expandedHeight: 240.0,
      pinned: true,
      elevation: 0,
      backgroundColor: AppConstants.primaryColor,
      leading: Padding(
        padding: const EdgeInsets.all(8.0),
        child: CircleAvatar(
          backgroundColor: Colors.black.withOpacity(0.3),
          child: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 18),
            onPressed: () => Navigator.pop(context),
          ),
        ),
      ),
      flexibleSpace: FlexibleSpaceBar(
        title: Text(
          dormName,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 18,
            shadows: [Shadow(color: Colors.black45, blurRadius: 10)],
          ),
        ),
        background: Stack(
          fit: StackFit.expand,
          children: [
            Hero(
              tag: 'dorm_image_$dormId',
              child: imageUrl.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: imageUrl,
                      fit: BoxFit.cover,
                    )
                  : Container(color: AppConstants.primaryColor),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withOpacity(0.4),
                    Colors.transparent,
                    Colors.black.withOpacity(0.7),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWasherList(AppProvider appProvider) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .where('Dormitory_ID', isEqualTo: dormId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SliverFillRemaining(child: Center(child: CircularProgressIndicator()));
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return SliverFillRemaining(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.local_laundry_service_outlined, size: 64, color: Colors.grey.shade300),
                  const SizedBox(height: 16),
                  Text(
                    appProvider.translate('ไม่มีเครื่องซักผ้าในหอพักนี้', 'No washing machines'),
                    style: const TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                ],
              ),
            ),
          );
        }

        final washers = snapshot.data!.docs;

        return SliverPadding(
          padding: const EdgeInsets.all(20),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                var data = washers[index].data() as Map<String, dynamic>;
                String name = data['Washer_name'] ?? 'Machine';
                String status = data['Washer_status'] ?? 'ready';
                int price = int.tryParse(data['Washer_price']?.toString() ?? '40') ?? 40;
                String location = data['Washer_location'] ?? dormName;
                String maxLoad = data['Washer_maxload']?.toString() ?? '10';

                bool isBusy = status == 'busy';

                return Container(
                  margin: const EdgeInsets.only(bottom: 16),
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
                    border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.05)),
                  ),
                  child: InkWell(
                    onTap: () {
                      final currentUid = FirebaseAuth.instance.currentUser?.uid;
                      final washerUserId = data['Current_User_ID'];
                      
                      if (isBusy && washerUserId != currentUid) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(appProvider.translate('เครื่องนี้กำลังถูกใช้งานโดยผู้ใช้อื่น', 'This machine is being used by another user')),
                            backgroundColor: AppConstants.warningColor,
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                        return;
                      }
                      
                      _navigateToWash(context, washers[index].id, name, location, price, status, data['Washer_finish_time']);
                    },
                    borderRadius: BorderRadius.circular(24),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isBusy ? Colors.orange.withOpacity(0.1) : AppConstants.primaryColor.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Icon(
                              Icons.local_laundry_service_rounded,
                              color: isBusy ? Colors.orange : AppConstants.primaryColor,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, letterSpacing: -0.5),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: isBusy ? Colors.orange : AppConstants.successColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      isBusy 
                                        ? appProvider.translate('กำลังทำงาน', 'In Use') 
                                        : appProvider.translate('พร้อมใช้งาน • ฿$price', 'Ready • ฿$price'),
                                      style: TextStyle(
                                        color: isBusy ? Colors.orange : AppConstants.successColor, 
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Icon(Icons.location_on_outlined, color: Theme.of(context).hintColor, size: 14),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        location,
                                        style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Icon(Icons.fitness_center_outlined, color: Theme.of(context).hintColor, size: 14),
                                    const SizedBox(width: 4),
                                    Text(
                                      '$maxLoad kg',
                                      style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, color: Theme.of(context).iconTheme.color?.withOpacity(0.3)),
                        ],
                      ),
                    ),
                  ),
                );
              },
              childCount: washers.length,
            ),
          ),
        );
      },
    );
  }

  void _navigateToWash(BuildContext context, String id, String name, String loc, int price, String status, dynamic finishTime) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => WashScreen(
          washerId: id,
          dormitoryId: dormId,
          washerName: name,
          location: loc,
          price: price,
          initialStatus: status,
          initialFinishTime: finishTime,
        ),
      ),
    );
  }
}
