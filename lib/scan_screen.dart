import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'wash_screen.dart';
import 'navbar.dart';
import 'manual_entry_screen.dart'; // 🌟 1. นำเข้าหน้ากรอกรหัสด้วยมือ

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  bool _isProcessing = false; // ป้องกันการสแกนซ้ำรัวๆ
  MobileScannerController cameraController = MobileScannerController();

  // ==========================================
  // ฟังก์ชันเมื่อสแกนเจอ QR Code
  // ==========================================
  Future<void> _processScannedData(String scannedNumber) async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);

    try {
      // 1. ค้นหาเครื่องซักผ้าจาก Washer_number ที่สแกนได้
      QuerySnapshot query = await FirebaseFirestore.instance
          .collection('WASHER')
          .where('Washer_number', isEqualTo: scannedNumber)
          .limit(1)
          .get();

      if (query.docs.isEmpty) {
        _showError('ไม่พบเครื่องซักผ้านี้ในระบบ (รหัส: $scannedNumber)');
        return;
      }

      DocumentSnapshot washerDoc = query.docs.first;
      var washerData = washerDoc.data() as Map<String, dynamic>;
      String status = washerData['Washer_status'] ?? 'ready';
      
      if (status != 'ready') {
        _showError('เครื่องนี้กำลังทำงานอยู่ครับ ไม่สามารถใช้งานได้');
        return;
      }

      // 2. ดึงชื่อหอพักมาประกอบเป็น Location
      String dormId = washerData['Dormitory_ID'] ?? '';
      String dormName = 'ไม่ระบุหอพัก';
      if (dormId.isNotEmpty) {
        DocumentSnapshot dormDoc = await FirebaseFirestore.instance.collection('DORMITORY').doc(dormId).get();
        if (dormDoc.exists) {
          dormName = (dormDoc.data() as Map<String, dynamic>)['Dormitory_name'] ?? dormName;
        }
      }

      String washerName = washerData['Washer_name'] ?? 'Machine';
      String location = washerData['Washer_location'] ?? 'N/A';
      int price = int.tryParse(washerData['Washer_price']?.toString() ?? '40') ?? 40;

      // 3. ปิดกล้องแล้วเด้งไปหน้าซักผ้า
      if (mounted) {
        cameraController.stop();
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => WashScreen(
              washerId: washerDoc.id,
              dormitoryId: dormId, // 🌟 ส่ง DormId ไปด้วย
              washerName: washerName,
              location: '$dormName $location',
              price: price,
              initialStatus: 'ready',
              initialFinishTime: null,
            ),
          ),
        );
      }
    } catch (e) {
      _showError('เกิดข้อผิดพลาดในการดึงข้อมูล');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), backgroundColor: Colors.redAccent));
    // รอ 3 วินาทีแล้วเปิดให้สแกนใหม่
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _isProcessing = false);
    });
  }

  @override
  void dispose() {
    cameraController.dispose(); // คืนหน่วยความจำ (RAM) ให้มือถือ
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // 📷 1. พื้นหลัง: กล้องสแกนเต็มจอ
          MobileScanner(
            controller: cameraController,
            onDetect: (capture) {
              final List<Barcode> barcodes = capture.barcodes;
              for (final barcode in barcodes) {
                if (barcode.rawValue != null) {
                  _processScannedData(barcode.rawValue!.trim());
                  break; 
                }
              }
            },
          ),
          
          // 🎨 2. เลเยอร์บังแสงรอบๆ ให้ตรงกลางสว่าง (เจาะรูตรงกลาง)
          ColorFiltered(
            colorFilter: ColorFilter.mode(
              Colors.black.withOpacity(0.6), // ความมืดของกรอบรอบนอก
              BlendMode.srcOut,
            ),
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.transparent,
              ),
              child: Center(
                // พื้นที่เจาะทะลุให้เห็นกล้องชัดๆ
                child: Container(
                  width: 250,
                  height: 250,
                  decoration: BoxDecoration(
                    color: Colors.black, // สีนี้จะเป็นตัวเจาะทะลุเลเยอร์มืด
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ),
          ),

          // 🔳 3. เลเยอร์เส้นขอบ และ ข้อความ (อยู่บนสุด)
          SafeArea(
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(20.0),
                  child: Text('สแกน QR Code หน้าตู้ซักผ้า', 
                    style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)
                  ),
                ),
                
                const Spacer(), // ดันลงมาตรงกลาง
                
                // เส้นขอบสีฟ้าที่อยู่ตรงกลางเป๊ะๆ
                Center(
                  child: Container(
                    width: 250,
                    height: 250,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.blueAccent, width: 4),
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),

                const Spacer(), // ดันขึ้นจากข้างล่าง

                // โชว์จุดโหลดตอนกำลังดึงข้อมูล
                if (_isProcessing)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 20),
                    child: CircularProgressIndicator(color: Colors.blueAccent),
                  ),
                  
                const Text('นำกรอบให้ตรงกับ QR Code', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 25),

                // 🌟 2. ปุ่มกดไปหน้ากรอกรหัสด้วยมือ
                Padding(
                  padding: const EdgeInsets.only(bottom: 25, left: 30, right: 30),
                  child: SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white.withOpacity(0.9), // สีขาวขุ่นสวยๆ
                        foregroundColor: Colors.blueAccent.shade700,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.keyboard),
                      label: const Text('กรอกรหัสเครื่องเอง', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      onPressed: () {
                        // ปิดกล้องชั่วคราวเพื่อประหยัด RAM
                        cameraController.stop(); 
                        
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const ManualEntryScreen()),
                        ).then((_) {
                          // 🌟 เปิดกล้องใหม่เมื่อกดย้อนกลับมาจากหน้ากรอกรหัส
                          if (mounted) {
                            cameraController.start();
                          }
                        });
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: const CustomNavbar(selectedIndex: 1), 
    );
  }
}