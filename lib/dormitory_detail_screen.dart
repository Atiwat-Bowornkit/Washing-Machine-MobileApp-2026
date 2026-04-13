import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'wash_screen.dart';

class DormitoryDetailScreen extends StatefulWidget {
  final String dormName; 
  final String dormId; 

  const DormitoryDetailScreen({super.key, required this.dormName, required this.dormId});

  @override
  State<DormitoryDetailScreen> createState() => _DormitoryDetailScreenState();
}

class _DormitoryDetailScreenState extends State<DormitoryDetailScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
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
            child: Text(widget.dormName, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.black87)),
          ),
        ],
      ),
    );
  }

  Widget _buildMachineList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('WASHER').where('Dormitory_ID', isEqualTo: widget.dormId).snapshots(),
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
                  if (isReady) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => WashScreen(
                          washerId: washerId, 
                          washerName: washerName, 
                          location: '${widget.dormName} $location', 
                          price: price,
                          initialStatus: 'ready', // ส่งสถานะว่าเครื่องว่าง
                          initialFinishTime: null, // ยังไม่มีเวลาเสร็จ
                        )
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('เครื่องนี้ไม่ว่างครับ'), backgroundColor: Colors.redAccent));
                  }
                },
              ),
            );
          },
        );
      },
    );
  }
}