import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // 🌟 เพิ่ม Supabase
import 'firebase_options.dart'; 
import 'auth_screens.dart';
import 'auth_gate.dart';
import 'notification_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // ==========================================
  // 🌟 เริ่มต้น Supabase (นำ Key มาใส่ที่นี่)
  // ==========================================
  await Supabase.initialize(
    url: 'https://wiihkergvpvdjchiiklm.supabase.co',       // 👈 1. ใส่ Project URL จาก Supabase
    anonKey: 'sb_publishable_EQ_OVkp43qqvimrXdgJuhA_jodUA1Jm', // 👈 2. ใส่ API Key (anon public) จาก Supabase
  );

  // ==========================================
  // 1. ส่วนของ Firebase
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
  // 2. ส่วนระบบแจ้งเตือนและเวลา
  // ==========================================
  try {
    await NotificationService().init(); 
    print("🔔 ระบบแจ้งเตือนและ Timezone พร้อมทำงาน 100%!");
  } catch (e) {
    print("❌ เกิดข้อผิดพลาดตอนเริ่มระบบแจ้งเตือน: $e");
  }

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
