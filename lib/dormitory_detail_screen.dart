import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart'; 
import 'wash_screen.dart';
import 'constants.dart';

class DormitoryDetailScreen extends StatefulWidget {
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
  State<DormitoryDetailScreen> createState() => _DormitoryDetailScreenState();
}

class _DormitoryDetailScreenState extends State<DormitoryDetailScreen> {

  Future<void> _openGoogleMaps() async {
    final String urlString = 'https://www.google.com/maps/dir/?api=1&destination=${widget.lat},${widget.lng}&travelmode=walking';
    final Uri googleMapsUrl = Uri.parse(urlString);
    
    try {
      if (await canLaunchUrl(googleMapsUrl)) {
        await launchUrl(googleMapsUrl, mode: LaunchMode.externalApplication);
      } else {
        throw 'Could not launch maps';
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ไม่สามารถเปิดแผนที่ได้ กรุณาติดตั้ง Google Maps'), backgroundColor: Colors.redAccent)
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppConstants.backgroundColor,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(context),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 25, vertical: 10),
              child: Text('เครื่องซักผ้าทั้งหมด', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
            ),
            Expanded(child: _buildMachineList()),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(bottomLeft: Radius.circular(30), bottomRight: Radius.circular(30)),
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios, color: Colors.black87),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    widget.dormName, 
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.black87),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue.shade50,
                    foregroundColor: AppConstants.primaryColor,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  icon: const Icon(Icons.directions, size: 20),
                  label: const Text('แผนที่', style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: _openGoogleMaps,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMachineList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .where('Dormitory_ID', isEqualTo: widget.dormId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) return const Center(child: Text('ยังไม่มีข้อมูลเครื่องซักผ้า', style: TextStyle(color: Colors.grey)));

        final machines = snapshot.data!.docs;

        return ListView.builder(
          itemCount: machines.length,
          padding: const EdgeInsets.all(25.0),
          itemBuilder: (context, index) {
            var data = machines[index].data() as Map<String, dynamic>;
            String washerId = machines[index].id;
            String washerName = data['Washer_name'] ?? 'Machine';
            String location = data['Washer_location'] ?? 'N/A';
            String status = data['Washer_status'] ?? 'ready';
            int price = int.tryParse(data['Washer_price']?.toString() ?? '40') ?? 40;
            Timestamp? finishTime = data['Washer_finish_time'];
            String? userId = data['Current_User_ID'];

            if (status == 'busy' && finishTime != null) {
              if (DateTime.now().isAfter(finishTime.toDate())) {
                status = 'ready';
                
                // 1. สั่งล้างข้อมูลเบื้องหลัง
                FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(washerId).update({
                  'Washer_status': 'ready',
                  'Washer_command': 0,
                  'Washer_finish_time': FieldValue.delete(),
                  'Current_User_ID': FieldValue.delete(),
                });

                // 2. บันทึกการแจ้งเตือน (ถ้ามีข้อมูลผู้ใช้)
                if (userId != null) {
                  FirebaseFirestore.instance
                      .collection(AppConstants.colUser)
                      .doc(userId)
                      .collection(AppConstants.colNotification)
                      .add({
                    'title': 'ซักผ้าเสร็จแล้ว! 👕',
                    'subtitle': 'เครื่อง $washerName ทำงานเสร็จเรียบร้อยแล้ว อย่าลืมมารับผ้านะครับ',
                    'timestamp': Timestamp.now(),
                    'type': 'wash',
                    'is_unread': true,
                  });
                }
              }
            }

            bool isReady = (status == 'ready');

            return Container(
              margin: const EdgeInsets.only(bottom: 15),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: isReady ? Colors.transparent : Colors.red.shade100),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))],
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                leading: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isReady ? Colors.green.shade50 : Colors.red.shade50,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(Icons.local_laundry_service, color: isReady ? Colors.green : Colors.redAccent, size: 28),
                ),
                title: Text(washerName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('📍 $location  •  ฿$price', style: const TextStyle(color: Colors.grey, fontSize: 13)),
                ),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                  decoration: BoxDecoration(
                    color: isReady ? Colors.green : Colors.redAccent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    isReady ? 'พร้อม' : 'ไม่ว่าง',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => WashScreen(
                        washerId: washerId, 
                        dormitoryId: widget.dormId, // 🌟 ส่ง DormId ไปด้วย
                        washerName: washerName, 
                        location: '${widget.dormName} $location', 
                        price: price,
                        initialStatus: status,
                        initialFinishTime: finishTime,
                      )
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}