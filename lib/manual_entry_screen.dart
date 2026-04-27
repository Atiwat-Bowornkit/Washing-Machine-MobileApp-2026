import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'wash_screen.dart';
import 'constants.dart';

class ManualEntryScreen extends StatefulWidget {
  const ManualEntryScreen({super.key});

  @override
  State<ManualEntryScreen> createState() => _ManualEntryScreenState();
}

class _ManualEntryScreenState extends State<ManualEntryScreen> {
  final TextEditingController _idController = TextEditingController();
  bool _isLoading = false;
  final int _pinLength = 6;

  Future<void> _checkWasherId() async {
    String washerNumber = _idController.text.trim();
    
    if (washerNumber.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('กรุณากรอกรหัสเครื่องซักผ้า'), backgroundColor: Colors.orange));
      return;
    }

    if (washerNumber.length != _pinLength) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('กรุณากรอกรหัสเครื่องให้ครบ 6 หลัก'), backgroundColor: Colors.orange));
      return;
    }

    setState(() => _isLoading = true);

    try {
      QuerySnapshot query = await FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .where('Washer_number', isEqualTo: washerNumber)
          .limit(1)
          .get();

      if (!mounted) return;

      if (query.docs.isNotEmpty) {
        DocumentSnapshot doc = query.docs.first;
        var data = doc.data() as Map<String, dynamic>;
        String status = data['Washer_status'] ?? 'ready';
        Timestamp? finishTime = data['Washer_finish_time'];
        String? userId = data['Current_User_ID'];
        String washerName = data['Washer_name'] ?? 'เครื่องซักผ้า';

        if (status == 'busy' && finishTime != null) {
          if (DateTime.now().isAfter(finishTime.toDate())) {
            status = 'ready'; 
            
            FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(doc.id).update({
              'Washer_status': 'ready',
              'Washer_command': 0,
              'Washer_finish_time': FieldValue.delete(),
              'Current_User_ID': FieldValue.delete(),
            });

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

        setState(() => _isLoading = false);

        if (status == 'ready') {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => WashScreen(
                washerId: doc.id,
                dormitoryId: data['Dormitory_ID'] ?? '',
                washerName: data['Washer_name'] ?? 'Machine',
                location: data['Washer_location'] ?? 'ไม่ได้ระบุตำแหน่ง',
                price: int.tryParse(data['Washer_price']?.toString() ?? '40') ?? 40,
                initialStatus: 'ready',
                initialFinishTime: null,
              ),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('เครื่องนี้ไม่ว่างครับ กำลังมีคนใช้งาน'), backgroundColor: Colors.redAccent));
        }
      } else {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ไม่พบเครื่องซักผ้ารหัสนี้ในระบบ'), backgroundColor: Colors.redAccent));
      }
    } catch (e) {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('เกิดข้อผิดพลาด: $e'), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppConstants.backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.close, color: Colors.black87), onPressed: () => Navigator.pop(context)),
        title: const Text('กรอกรหัสเครื่อง', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(30.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: Colors.blue.shade50, shape: BoxShape.circle),
                child: const Icon(Icons.keyboard, size: 50, color: AppConstants.primaryColor),
              ),
              const SizedBox(height: 30),
              const Text('กรุณากรอกรหัส 6 หลัก\nที่แปะอยู่บนหน้าเครื่องซักผ้า', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Colors.black54)),
              const SizedBox(height: 40),
              
              // 🌟 PIN / OTP Input Style
              _buildPinInput(),
              
              const SizedBox(height: 60),
              SizedBox(
                width: double.infinity,
                height: 60,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppConstants.primaryColor,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  onPressed: _isLoading ? null : _checkWasherId,
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text('ยืนยันรหัสเครื่อง', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPinInput() {
    return Stack(
      children: [
        // Hidden TextField to handle input
        Opacity(
          opacity: 0,
          child: TextField(
            controller: _idController,
            maxLength: _pinLength,
            keyboardType: TextInputType.number, // ใช้แป้นพิมพ์ตัวเลข
            autofocus: true,
            onChanged: (value) {
              setState(() {});
              if (value.length == _pinLength) {
                // Optionally auto-submit when full
                // _checkWasherId();
              }
            },
          ),
        ),
        // Visual representation of PIN boxes
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(_pinLength, (index) {
            String char = "";
            if (_idController.text.length > index) {
              char = _idController.text[index];
            }
            bool isFocused = _idController.text.length == index;
            
            return Container(
              width: 45,
              height: 55,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isFocused ? AppConstants.primaryColor : Colors.grey.shade300,
                  width: 2,
                ),
                boxShadow: isFocused 
                  ? [BoxShadow(color: AppConstants.primaryColor.withOpacity(0.1), blurRadius: 8, spreadRadius: 1)]
                  : [],
              ),
              child: Center(
                child: Text(
                  char,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}
