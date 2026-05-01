import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'wash_screen.dart';
import 'constants.dart';
import 'app_provider.dart';

class DormitoryDetailScreen extends StatelessWidget {
  final String dormName;
  final String dormId;
  final double lat;
  final double lng;

  const DormitoryDetailScreen({
    super.key,
    required this.dormName,
    required this.dormId,
    required this.lat,
    required this.lng,
  });

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(dormName, style: const TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection(AppConstants.colWasher)
            .where('Dormitory_ID', isEqualTo: dormId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.local_laundry_service_outlined, size: 64, color: Colors.grey),
                  const SizedBox(height: 16),
                  Text(
                    appProvider.translate('ไม่มีเครื่องซักผ้าในหอพักนี้', 'No washing machines in this dormitory'),
                    style: const TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                ],
              ),
            );
          }

          final washers = snapshot.data!.docs;

          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: washers.length,
            itemBuilder: (context, index) {
              var data = washers[index].data() as Map<String, dynamic>;
              String name = data['Washer_name'] ?? 'Machine';
              String status = data['Washer_status'] ?? 'ready';
              int price = int.tryParse(data['Washer_price']?.toString() ?? '40') ?? 40;
              String location = data['Washer_location'] ?? dormName;

              bool isBusy = status == 'busy';

              return Card(
                margin: const EdgeInsets.only(bottom: 15),
                elevation: 0,
                color: Theme.of(context).cardColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: Theme.of(context).dividerColor.withOpacity(0.1)),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(15),
                  leading: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isBusy ? Colors.orange.withOpacity(0.1) : Colors.green.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.local_laundry_service,
                      color: isBusy ? Colors.orange : Colors.green,
                    ),
                  ),
                  title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  subtitle: Text(
                    isBusy 
                      ? appProvider.translate('กำลังทำงาน', 'In Use') 
                      : appProvider.translate('ว่าง • ฿$price', 'Ready • ฿$price'),
                    style: TextStyle(color: isBusy ? Colors.orange : Colors.green, fontWeight: FontWeight.w500),
                  ),
                  trailing: ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => WashScreen(
                            washerId: washers[index].id,
                            dormitoryId: dormId,
                            washerName: name,
                            location: location,
                            price: price,
                            initialStatus: status,
                            initialFinishTime: data['Washer_finish_time'],
                          ),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isBusy ? Colors.grey.shade300 : AppConstants.primaryColor,
                      foregroundColor: isBusy ? Colors.grey.shade600 : Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      isBusy 
                        ? appProvider.translate('ดูสถานะ', 'Check Status') 
                        : appProvider.translate('จองเลย', 'Book Now'),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
