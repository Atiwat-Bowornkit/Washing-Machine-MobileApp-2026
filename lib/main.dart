import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart'; // ดึงกุญแจ Firebase ของคุณมาใช้
import 'auth_screens.dart';


void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  print("🚀 กำลังเริ่มต้น Firebase...");

  try {
    // เช็คว่ามี App อยู่หรือยัง ถ้าไม่มีให้เริ่มใหม่
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      ).timeout(const Duration(seconds: 10)); // ถ้าเกิน 10 วินาทีให้เลิกคอย
    }
    print("✅ Firebase เชื่อมต่อสำเร็จ!");
  } catch (e) {
    print("❌ เกิดข้อผิดพลาดตอนเริ่ม Firebase: $e");
    // ถึงจะ Error ก็ให้รันแอปต่อไปก่อนเพื่อดูหน้าจอ
  }

  runApp(const SmartWasherApp());
}

class SmartWasherApp extends StatelessWidget {
  const SmartWasherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smart Dashboard',
      debugShowCheckedModeBanner: false, // เอาป้าย Debug มุมขวาบนออก
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: LoginScreen(),
    );
  }
}
class WasherControlScreen extends StatelessWidget {
  const WasherControlScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Smart Laundry Dashboard', style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.blueAccent,
        centerTitle: true,
      ),
      body: SingleChildScrollView( // ป้องกันหน้าจอเกินในมือถือเครื่องเล็ก
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 30),
              
              // ==========================================
              // ส่วนที่ 1: หน้าจอแสดงสถานะแบบ Real-time
              // ==========================================
              StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance.collection('washer').doc('W001').snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                      print("Firebase Error: ${snapshot.error}"); 
                    }
                    
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const CircularProgressIndicator();
                    }

                    if (!snapshot.hasData || !snapshot.data!.exists) {
                      // ถ้ามันมาตกที่ตรงนี้ แปลว่าหา Document "washer/W001" ไม่เจอจริงๆ
                      return const Text('ไม่พบ Document ชื่อ W001 ใน Collection washer');
                    }

                  var data = snapshot.data!.data() as Map<String, dynamic>;
                  
                  // ดึงข้อมูลใหม่ที่เพิ่งเพิ่มใน Firebase
                  
                  // ลบของเก่าที่มี 2 ชุดออก แล้ววางแทนด้วยชุดนี้ชุดเดียวครับ:
                      String name = data['washer_name'] ?? 'ไม่ระบุชื่อ'; 
                      String brand = data['brand'] ?? 'ไม่ระบุยี่ห้อ';   
                      String status = data['status'] ?? 'offline';
                      String command = data['command'] ?? 'none';

                  return Column(
                    children: [
                      Text(
                        '$name ($brand)',
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 15),
                      Container(
                        padding: const EdgeInsets.all(25),
                        margin: const EdgeInsets.symmetric(horizontal: 20),
                        decoration: BoxDecoration(
                          color: status == 'in_use' ? Colors.green.shade50 : Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: status == 'in_use' ? Colors.green : Colors.blueAccent, 
                            width: 2
                          ),
                        ),
                        child: Column(
                          children: [
                            const Text('สถานะการทำงาน', style: TextStyle(fontSize: 16)),
                            Text(
                              status.toUpperCase(),
                              style: TextStyle(
                                fontSize: 32, 
                                fontWeight: FontWeight.w900, 
                                color: status == 'in_use' ? Colors.green : Colors.blueAccent
                              ),
                            ),
                            const Divider(height: 30),
                            Text('คำสั่งล่าสุดจากแอป: $command', style: const TextStyle(fontSize: 16)),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              
              const SizedBox(height: 50),
              
              // ==========================================
              // ส่วนที่ 2: แผงควบคุม (Control Panel)
              // ==========================================
              const Text('ควบคุมเครื่องซักผ้า', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              
              // 🟢 ปุ่ม ON
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  minimumSize: const Size(250, 60),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
                icon: const Icon(Icons.play_arrow, color: Colors.white, size: 30),
                label: const Text('สั่งเริ่มทำงาน (ON)', style: TextStyle(color: Colors.white, fontSize: 20)),
                onPressed: () => _sendCommand(context, 'ON'),
              ),
              
              const SizedBox(height: 20),

              // 🔴 ปุ่ม OFF
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  minimumSize: const Size(250, 60),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
                icon: const Icon(Icons.stop, color: Colors.white, size: 30),
                label: const Text('สั่งหยุดทำงาน (OFF)', style: TextStyle(color: Colors.white, fontSize: 20)),
                onPressed: () => _sendCommand(context, 'OFF'),
              ),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  // ฟังก์ชันแยกสำหรับส่งคำสั่ง เพื่อให้โค้ดดูสะอาดขึ้น
  void _sendCommand(BuildContext context, String cmd) async {
    try {
      // ใช้ .update เพื่อไม่ให้ไปทับข้อมูล brand, history หรือ dorm_id
      await FirebaseFirestore.instance.collection('washer').doc('W001').update({
        'command': cmd,
      });
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('ส่งคำสั่ง $cmd สำเร็จ!'),
          backgroundColor: cmd == 'ON' ? Colors.green : Colors.red,
          duration: const Duration(seconds: 1),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('เกิดข้อผิดพลาด: $e'), backgroundColor: Colors.orange),
      );
      
    }
  }
}