import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class TopupScreen extends StatefulWidget {
  const TopupScreen({super.key});

  @override
  State<TopupScreen> createState() => _TopupScreenState();
}

class _TopupScreenState extends State<TopupScreen> {
  final User? currentUser = FirebaseAuth.instance.currentUser;
  int _selectedAmount = 0; // เก็บค่าจำนวนเงินที่ผู้ใช้เลือก
  bool _isLoading = false;

  // รายการจำนวนเงินให้เลือกกดไวๆ
  final List<int> _amountOptions = [50, 100, 200, 500, 1000];

  // ==========================================
  // ฟังก์ชันเติมเงินเข้า Firebase
  // ==========================================
  Future<void> _processTopup() async {
    if (_selectedAmount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('กรุณาเลือกจำนวนเงินที่ต้องการเติม'), backgroundColor: Colors.orange));
      return;
    }

    if (currentUser == null) return;

    setState(() => _isLoading = true);

    try {
      DocumentReference userRef = FirebaseFirestore.instance.collection('USER').doc(currentUser!.uid);
      // 🌟 สร้าง Reference สำหรับประวัติการเติมเงิน (สร้าง ID ใหม่ให้อัตโนมัติ)
      DocumentReference historyRef = FirebaseFirestore.instance.collection('TOPUP_HISTORY').doc();

      // ใช้ Transaction เพื่อความปลอดภัย ดึงยอดเก่ามาบวกยอดใหม่
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        DocumentSnapshot userSnap = await transaction.get(userRef);
        
        if (!userSnap.exists) {
          throw Exception("ไม่พบข้อมูลผู้ใช้");
        }

        var balanceData = (userSnap.data() as Map<String, dynamic>)['User_balance'] ?? 0;
        int currentBalance = (balanceData is num) ? balanceData.toInt() : (int.tryParse(balanceData.toString()) ?? 0);

        // บวกเงินเพิ่มเข้าไป
        int newBalance = currentBalance + _selectedAmount;
        transaction.update(userRef, {'User_balance': newBalance});

        // 🌟 บันทึกประวัติการเติมเงินลงใน TOPUP_HISTORY
        transaction.set(historyRef, {
          'User_ID': currentUser!.uid,
          'Topup_amount': _selectedAmount,
          'Topup_timestamp': Timestamp.now(),
          'Topup_status': 'success', 
        });

        // 🌟 บันทึกการแจ้งเตือน
        DocumentReference notifyRef = FirebaseFirestore.instance
            .collection('USER')
            .doc(currentUser!.uid)
            .collection('NOTIFICATION')
            .doc();
        transaction.set(notifyRef, {
          'title': 'เติมเงินสำเร็จ',
          'subtitle': 'ยอดเงิน ฿$_selectedAmount ถูกเพิ่มเข้าวอลเล็ตของคุณแล้ว',
          'timestamp': Timestamp.now(),
          'type': 'topup',
          'is_unread': true,
        });
      });

      // แจ้งเตือนสำเร็จและเด้งกลับหน้าโฮม
      if (mounted) {
        setState(() => _isLoading = false);
        _showSuccessDialog();
      }
    } catch (e) {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('เกิดข้อผิดพลาด: $e'), backgroundColor: Colors.red));
    }
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle, color: Colors.green, size: 80),
            const SizedBox(height: 20),
            const Text('เติมเงินสำเร็จ!', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Text('ยอดเงิน ฿$_selectedAmount ถูกเพิ่มเข้ากระเป๋าแล้ว', style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 25),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent.shade700,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () {
                  Navigator.pop(context); // ปิด Dialog
                  Navigator.pop(context); // กลับไปหน้า Home
                },
                child: const Text('กลับสู่หน้าหลัก', style: TextStyle(color: Colors.white, fontSize: 16)),
              ),
            )
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios, color: Colors.black87), onPressed: () => Navigator.pop(context)),
        title: const Text('เติมเงิน', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildCurrentBalance(),
            const SizedBox(height: 30),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 25),
              child: Text('เลือกจำนวนเงิน', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
            ),
            const SizedBox(height: 15),
            _buildAmountGrid(),
            const Spacer(),
            _buildConfirmButton(),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  // แถบโชว์ยอดเงินปัจจุบัน
  Widget _buildCurrentBalance() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 25, vertical: 10),
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 15, offset: const Offset(0, 5))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // 🌟 ใช้ Expanded ครอบฝั่งซ้าย เพื่อให้มันกินพื้นที่ที่เหลือและไม่ดันฝั่งขวา
          Expanded(
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(15)),
                  child: Icon(Icons.account_balance_wallet, color: Colors.blueAccent.shade700, size: 28),
                ),
                const SizedBox(width: 15),
                // 🌟 ใช้ Flexible ครอบ Text เพื่อให้ข้อความตัดบรรทัดหรือย่อตัวลงได้ถ้าพื้นที่ไม่พอ
                const Flexible(
                  child: Text(
                    'ยอดเงินปัจจุบัน', 
                    style: TextStyle(fontSize: 16, color: Colors.black54),
                    overflow: TextOverflow.ellipsis, // ถ้าชื่อยาวเกินให้ขึ้น ...
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance.collection('USER').doc(currentUser?.uid).snapshots(),
            builder: (context, snapshot) {
              String balance = '0';
              if (snapshot.hasData && snapshot.data!.exists) {
                var data = snapshot.data!.data() as Map<String, dynamic>;
                balance = data['User_balance']?.toString() ?? '0';
              }
              return Text(
                '฿$balance', 
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.black87),
              );
            },
          ),
        ],
      ),
    );
  }

  // ตารางปุ่มเลือกเงิน
  Widget _buildAmountGrid() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 25),
      child: Wrap(
        spacing: 15,
        runSpacing: 15,
        children: _amountOptions.map((amount) {
          bool isSelected = _selectedAmount == amount;
          return GestureDetector(
            onTap: () => setState(() => _selectedAmount = amount),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: (MediaQuery.of(context).size.width - 65) / 2, // แบ่ง 2 คอลัมน์
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: BoxDecoration(
                color: isSelected ? Colors.blueAccent.shade700 : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: isSelected ? Colors.blueAccent.shade700 : Colors.grey.shade200, width: 2),
                boxShadow: isSelected ? [BoxShadow(color: Colors.blueAccent.withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 4))] : [],
              ),
              child: Center(
                child: Text(
                  '฿$amount',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? Colors.white : Colors.black87,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ปุ่มกดยืนยันด้านล่าง
  Widget _buildConfirmButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 25),
      child: SizedBox(
        width: double.infinity,
        height: 65,
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: _selectedAmount > 0 ? Colors.green : Colors.grey.shade300,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            elevation: _selectedAmount > 0 ? 5 : 0,
          ),
          onPressed: (_selectedAmount > 0 && !_isLoading) ? _processTopup : null,
          child: _isLoading 
            ? const CircularProgressIndicator(color: Colors.white)
            : Text(
                _selectedAmount > 0 ? 'ยืนยันการเติมเงิน ฿$_selectedAmount' : 'กรุณาเลือกจำนวนเงิน',
                style: TextStyle(color: _selectedAmount > 0 ? Colors.white : Colors.grey.shade600, fontSize: 18, fontWeight: FontWeight.bold),
              ),
        ),
      ),
    );
  }
}