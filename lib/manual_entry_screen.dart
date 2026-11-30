import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'constants.dart';
import 'app_provider.dart';
import 'package:provider/provider.dart';
import 'wash_screen.dart';
import 'washer_access.dart';

class ManualEntryScreen extends StatefulWidget {
  const ManualEntryScreen({super.key});

  @override
  State<ManualEntryScreen> createState() => _ManualEntryScreenState();
}

class _ManualEntryScreenState extends State<ManualEntryScreen> {
  final TextEditingController _idController = TextEditingController();
  bool _isLoading = false;

  Future<void> _searchWasher(AppProvider appProvider) async {
    String washerId = _idController.text.trim();
    if (washerId.isEmpty) return;

    setState(() => _isLoading = true);

    try {
      DocumentSnapshot doc = await FirebaseFirestore.instance
          .collection(AppConstants.colWasher)
          .doc(washerId)
          .get();

      if (doc.exists) {
        var data = doc.data() as Map<String, dynamic>;

        // 🚀 MAINTENANCE CHECK
        if (AppConstants.washerStatusOf(data['Washer_status']) == AppConstants.washerMaintenance) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(appProvider.translate('เครื่องนี้กำลังปิดปรับปรุง ไม่สามารถใช้งานได้', 'This machine is under maintenance and cannot be used')),
                backgroundColor: AppConstants.errorColor,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              ),
            );
          }
          return;
        }

        // 🚀 OFFLINE DETECTION
        Timestamp? lastSeen = data['Washer_last_seen'];
        if (lastSeen != null) {
          final diff = DateTime.now().difference(lastSeen.toDate());
          if (diff.inMinutes >= AppConstants.offlineThresholdMinutes) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(appProvider.translate('เครื่องนี้ขาดการเชื่อมต่อ (Offline)', 'This machine is offline')),
                  backgroundColor: AppConstants.offlineColor,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
              );
            }
            return;
          }
        }

        // 👥 มีคิวอยู่และไม่ใช่คิวของเรา → แจ้ง แล้วกลับหน้าหลัก
        if (!mounted) return;
        final allowed = await checkQueueAccess(context, doc.id, data['Washer_name'] ?? 'เครื่องซักผ้า', appProvider);
        if (!allowed) return;

        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => WashScreen(
                washerId: doc.id,
                dormitoryId: data['Dormitory_ID'] ?? '',
                washerName: data['Washer_name'] ?? 'Machine',
                location: data['Washer_location'] ?? '',
                price: int.tryParse(data['Washer_price']?.toString() ?? '40') ?? 40,
                initialStatus: AppConstants.washerStatusOf(data['Washer_status']),
                initialFinishTime: data['Washer_finish_time'],
              ),
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(appProvider.translate('ไม่พบรหัสเครื่องนี้', 'Washer ID not found')),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          appProvider.translate('กรอกรหัสเครื่อง', 'Manual Entry'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, color: isDark ? Colors.white : Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppConstants.padding),
        child: Column(
          children: [
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(30),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppConstants.primaryTextOf(context).withValues(alpha: 0.1),
                    blurRadius: 30,
                    spreadRadius: 10,
                  )
                ],
              ),
              child: Icon(
                Icons.keyboard_alt_outlined,
                size: 80,
                color: AppConstants.primaryTextOf(context),
              ),
            ),
            const SizedBox(height: 40),
            Text(
              appProvider.translate('กรุณากรอกรหัสเครื่องซักผ้า', 'Please enter washer ID'),
              style: TextStyle(
                fontSize: 18, 
                fontWeight: FontWeight.bold,
                color: Theme.of(context).textTheme.titleLarge?.color
              ),
            ),
            const SizedBox(height: 10),
            Text(
              appProvider.translate('รหัสจะติดอยู่ที่สติกเกอร์บนเครื่อง', 'ID can be found on the machine sticker'),
              style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 40),
            TextField(
              controller: _idController,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 24, 
                fontWeight: FontWeight.bold, 
                letterSpacing: 4,
                color: Theme.of(context).textTheme.bodyLarge?.color
              ),
              decoration: InputDecoration(
                hintText: 'WASHER-XXX',
                hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 20, letterSpacing: 0),
                filled: true,
                fillColor: Theme.of(context).cardColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide(color: AppConstants.primaryTextOf(context), width: 2),
                ),
              ),
            ),
            const SizedBox(height: 60),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppConstants.primaryOf(context),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  elevation: 0,
                ),
                onPressed: _isLoading ? null : () => _searchWasher(appProvider),
                child: _isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(
                        appProvider.translate('ตรวจสอบรหัส', 'Verify ID'),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
