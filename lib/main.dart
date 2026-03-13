import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart'; // ไฟล์นี้ระบบสร้างให้อัตโนมัติจากตอนทำ flutterfire configure

void main() async {
  // ต้องมี 2 บรรทัดนี้เสมอเมื่อใช้ Firebase
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IoT Dashboard',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const SensorDashboard(),
    );
  }
}

class SensorDashboard extends StatelessWidget {
  const SensorDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sensor Data (Real-time)', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        centerTitle: true,
      ),
      // StreamBuilder จะคอยเฝ้าดูข้อมูล ถ้ายอดใน Firebase เปลี่ยน หน้าแอปจะเปลี่ยนตามทันที
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('sensers').snapshots(),
        builder: (context, snapshot) {
          // 1. ระหว่างรอโหลดข้อมูล
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          // 2. ถ้ามี Error
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          // 3. ถ้าไม่มีข้อมูลเลย
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(child: Text('ยังไม่มีข้อมูลจากเซ็นเซอร์'));
          }

          // 4. มีข้อมูล นำมาสร้างเป็น List หน้าจอ
          return ListView(
            padding: const EdgeInsets.all(16),
            children: snapshot.data!.docs.map((DocumentSnapshot document) {
              // ดึงข้อมูลแต่ละ Document แปลงเป็น Map
              Map<String, dynamic> data = document.data()! as Map<String, dynamic>;
              
              // เช็คว่ามี field ชื่อ temperature และ humidity หรือไม่ (ป้องกันแอปเด้งถ้าพิมพ์ชื่อผิด)
              String temp = data.containsKey('temperature') ? data['temperature'].toString() : '--';
              String humid = data.containsKey('humidity') ? data['humidity'].toString() : '--';

              return Card(
                elevation: 4,
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Icon(Icons.thermostat, color: Colors.orange, size: 40),
                          Text('อุณหภูมิ: $temp °C', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const Divider(height: 30),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Icon(Icons.water_drop, color: Colors.blue, size: 40),
                          Text('ความชื้น: $humid %', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}