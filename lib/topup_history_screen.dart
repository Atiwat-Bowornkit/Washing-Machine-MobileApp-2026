import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'constants.dart';

class TopupHistoryScreen extends StatelessWidget {
  const TopupHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          'ประวัติการเติมเงิน', 
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87, 
            fontWeight: FontWeight.bold
          )
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, color: isDark ? Colors.white : Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection(AppConstants.colTopupHistory)
            .where('User_ID', isEqualTo: currentUser?.uid)
            .where('Topup_status', isEqualTo: 'success')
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
                  Icon(Icons.history_rounded, size: 64, color: isDark ? Colors.white24 : Colors.grey),
                  const SizedBox(height: 16),
                  Text(
                    'ยังไม่มีประวัติการเติมเงิน', 
                    style: TextStyle(color: isDark ? Colors.white54 : Colors.grey, fontSize: 16)
                  ),
                ],
              ),
            );
          }

          var docs = snapshot.data!.docs;
          // Sort manually since we don't have a composite index for where + orderBy yet
          docs.sort((a, b) {
            var timeA = (a.data() as Map<String, dynamic>)['Topup_timestamp'] as Timestamp?;
            var timeB = (b.data() as Map<String, dynamic>)['Topup_timestamp'] as Timestamp?;
            if (timeA == null || timeB == null) return 0;
            return timeB.compareTo(timeA);
          });

          return ListView.builder(
            itemCount: docs.length,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            itemBuilder: (context, index) {
              var data = docs[index].data() as Map<String, dynamic>;
              int amount = data['Topup_amount'] ?? 0;
              Timestamp? timestamp = data['Topup_timestamp'];

              String dateString = '';
              if (timestamp != null) {
                DateTime dt = timestamp.toDate();
                dateString = '${dt.day}/${dt.month}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} น.';
              }

              return Container(
                margin: const EdgeInsets.only(bottom: 15),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: isDark ? Colors.black26 : Colors.black.withOpacity(0.02), 
                      blurRadius: 10, 
                      offset: const Offset(0, 2)
                    )
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.green.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.add_rounded, color: Colors.green),
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('เติมเงินสำเร็จ', 
                            style: TextStyle(
                              fontWeight: FontWeight.bold, 
                              fontSize: 16,
                              color: isDark ? Colors.white : Colors.black87
                            )
                          ),
                          const SizedBox(height: 4),
                          Text(dateString, style: TextStyle(color: isDark ? Colors.white54 : Colors.grey, fontSize: 13)),
                        ],
                      ),
                    ),
                    Text(
                      '+฿$amount',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.green),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
