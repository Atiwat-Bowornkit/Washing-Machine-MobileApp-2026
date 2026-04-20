import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart'; 
import 'auth_screens.dart';
import 'auth_gate.dart';
import 'notification_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // ==========================================
  // 1. ส่วนของ Firebase (จับแยกไว้ในห้องของตัวเอง)
  // ==========================================
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    print("✅ Firebase เชื่อมต่อสำเร็จ!");
  } catch (e) {
    print("⚠️ ข้อความจาก Firebase (ไม่กระทบแอป): $e");
  }

  // ==========================================
  // 🌟 2. ส่วนระบบแจ้งเตือนและเวลา (ย้ายออกมานอกสุด!)
  // ==========================================
  try {
    await NotificationService().init(); 
    print("🔔 ระบบแจ้งเตือนและ Timezone พร้อมทำงาน 100%!");
  } catch (e) {
    print("❌ เกิดข้อผิดพลาดตอนเริ่มระบบแจ้งเตือน: $e");
  }

  // 3. รันแอป
  runApp(const SmartWasherApp());
}

class SmartWasherApp extends StatelessWidget {
  const SmartWasherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smart Dashboard',
      debugShowCheckedModeBanner: false, 
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const AuthGate(),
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
      body: SingleChildScrollView( 
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 30),
              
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
                      return const Text('ไม่พบ Document ชื่อ W001 ใน Collection washer');
                    }

                  var data = snapshot.data!.data() as Map<String, dynamic>;
                  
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
              
              const Text('ควบคุมเครื่องซักผ้า', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              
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

 
  void _sendCommand(BuildContext context, String cmd) async {
    try {
      if (cmd == 'ON') {
        // 🌟 1. กำหนดเวลาที่เครื่องจะซักเสร็จ (สมมติว่าซัก 30 นาที)
        // (ถ้าใช้เทสระบบ ให้เปลี่ยน .add(const Duration(minutes: 30)) เป็น .add(const Duration(seconds: 15)) เพื่อเทส 15 วินาทีได้ครับ)
        DateTime finishTime = DateTime.now().add(const Duration(seconds: 10));

        // 🌟 2. อัปเดต Firebase ให้สถานะเปลี่ยน และส่งเวลาเสร็จไปด้วย
        await FirebaseFirestore.instance.collection('washer').doc('W001').update({
          'command': cmd, // ส่งคำสั่ง ON (หรือเปลี่ยนเป็น 1 ถ้า ESP32 ใช้ตัวเลข)
          'status': 'in_use',
          'finish_time': Timestamp.fromDate(finishTime), // บันทึกเวลาเสร็จลงฐานข้อมูล
        });

        // 🌟 3. ตั้งเวลาให้มือถือแจ้งเตือนเมื่อถึงเวลา finishTime
        await NotificationService().scheduleNotification(
          1, // รหัสการแจ้งเตือน (ID)
          'ซักผ้าเสร็จแล้ว! 👕✨',
          'ตู้ซักผ้า W001 ของคุณทำงานเสร็จเรียบร้อยแล้ว อย่าลืมไปรับผ้านะครับ',
          finishTime,
        );

      } else if (cmd == 'OFF') {
        // 🌟 กรณีสั่งหยุดทำงาน (OFF)
        await FirebaseFirestore.instance.collection('washer').doc('W001').update({
          'command': cmd, // ส่งคำสั่ง OFF (หรือเปลี่ยนเป็น 0)
          'status': 'ready', // หรือ 'offline'
          'finish_time': FieldValue.delete(), // ลบเวลาที่ตั้งไว้ออก
        });
      }
      
      // แจ้ง Pop-up ด้านล่างว่าส่งคำสั่งสำเร็จ
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(cmd == 'ON' ? 'เริ่มซักผ้าและตั้งเวลาแจ้งเตือนแล้ว!' : 'สั่งหยุดการทำงานสำเร็จ!'),
            backgroundColor: cmd == 'ON' ? Colors.green : Colors.red,
            duration: const Duration(seconds: 2),
          ),
        );
      }

    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('เกิดข้อผิดพลาด: $e'), backgroundColor: Colors.orange),
        );
      }
    }
  }
}