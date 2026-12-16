import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'wash_screen.dart';
import 'washer_access.dart';
import 'manual_entry_screen.dart';
import 'constants.dart';
import 'app_provider.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  bool _isScanned = false;
  MobileScannerController cameraController = MobileScannerController();

  Future<void> _processQR(String code, AppProvider appProvider) async {
    if (_isScanned) return;
    setState(() => _isScanned = true);

    try {
      DocumentSnapshot doc = await FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(code).get();
      
      if (doc.exists) {
        var data = doc.data() as Map<String, dynamic>;
        
        // 🚀 MAINTENANCE CHECK
        if (AppConstants.washerStatusOf(data['Washer_status']) == AppConstants.washerMaintenance) {
          _showError(appProvider.translate('เครื่องนี้กำลังปิดปรับปรุง ไม่สามารถใช้งานได้', 'This machine is under maintenance and cannot be used'));
          return;
        }

        // 🚀 OFFLINE DETECTION
        Timestamp? lastSeen = data['Washer_last_seen'];
        if (lastSeen != null) {
          final diff = DateTime.now().difference(lastSeen.toDate());
          if (diff.inMinutes >= AppConstants.offlineThresholdMinutes) {
            _showError(appProvider.translate('เครื่องนี้ขาดการเชื่อมต่อ (Offline)', 'This machine is offline'));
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
        _showError(appProvider.translate('ไม่พบข้อมูลเครื่องซักผ้านี้', 'Machine data not found'));
      }
    } catch (e) {
      _showError(appProvider.translate('เกิดข้อผิดพลาด: $e', 'An error occurred: $e'));
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), backgroundColor: Colors.red));
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _isScanned = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(appProvider.translate('สแกน QR Code', 'Scan QR Code'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: cameraController,
            builder: (context, state, child) {
              return IconButton(
                color: Colors.white,
                icon: state.torchState == TorchState.on 
                    ? const Icon(Icons.flash_on, color: Colors.yellow) 
                    : const Icon(Icons.flash_off, color: Colors.grey),
                onPressed: () => cameraController.toggleTorch(),
              );
            },
          ),
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: cameraController,
            builder: (context, state, child) {
              return IconButton(
                color: Colors.white,
                icon: state.cameraDirection == CameraFacing.front 
                    ? const Icon(Icons.camera_front) 
                    : const Icon(Icons.camera_rear),
                onPressed: () => cameraController.switchCamera(),
              );
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: cameraController,
            onDetect: (capture) {
              final List<Barcode> barcodes = capture.barcodes;
              for (final barcode in barcodes) {
                if (barcode.rawValue != null) {
                  _processQR(barcode.rawValue!, appProvider);
                }
              }
            },
          ),
          // QR Frame Overlay
          // ยกกรอบให้สูงกว่ากึ่งกลางจอ (-0.3) เพราะส่วนล่างมีข้อความ/ปุ่ม และสายตาอยู่ช่วงบน
          Align(
            alignment: const Alignment(0, -0.3),
            child: Container(
              width: 250, height: 250,
              decoration: BoxDecoration(
                border: Border.all(color: AppConstants.primaryColor, width: 4),
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          Positioned(
            bottom: 80, left: 0, right: 0,
            child: Center(
              child: Column(
                children: [
                  Text(
                    appProvider.translate('วาง QR Code ให้อยู่ในกรอบ', 'Align QR Code within the frame'),
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold, shadows: [Shadow(blurRadius: 10, color: Colors.black)]),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const ManualEntryScreen())),
                    icon: const Icon(Icons.keyboard),
                    label: Text(appProvider.translate('กรอกรหัสเครื่องเอง', 'Manual Entry')),
                  ),
                ],
              ),
            ),
          )
        ],
      ),
    );
  }
}