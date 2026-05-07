import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; 
import 'package:provider/provider.dart';
import 'firebase_options.dart'; 
import 'auth_screens.dart';
import 'auth_gate.dart';
import 'notification_service.dart';
import 'app_provider.dart';
import 'constants.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  await Supabase.initialize(
    url: 'https://wiihkergvpvdjchiiklm.supabase.co',       
    anonKey: 'sb_publishable_EQ_OVkp43qqvimrXdgJuhA_jodUA1Jm', 
  );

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

  try {
    await NotificationService().init(); 
    print("🔔 ระบบแจ้งเตือนและ Timezone พร้อมทำงาน 100%!");
  } catch (e) {
    print("❌ เกิดข้อผิดพลาดตอนเริ่มระบบแจ้งเตือน: $e");
  }

  runApp(
    ChangeNotifierProvider(
      create: (_) => AppProvider(),
      child: const SmartWasherApp(),
    ),
  );
}

class SmartWasherApp extends StatelessWidget {
  const SmartWasherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, appProvider, child) {
        return MaterialApp(
          title: 'SakPhaJaw',
          debugShowCheckedModeBanner: false, 
          themeMode: appProvider.isDarkMode ? ThemeMode.dark : ThemeMode.light,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: AppConstants.primaryColor, 
              primary: AppConstants.primaryColor,
              brightness: Brightness.light
            ),
            useMaterial3: true,
            scaffoldBackgroundColor: AppConstants.backgroundColor,
            cardTheme: CardThemeData(
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              color: Colors.white,
            ),
          ),
          darkTheme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: AppConstants.primaryColor, 
              primary: AppConstants.primaryColor,
              surface: AppConstants.darkSurfaceColor,
              brightness: Brightness.dark
            ),
            useMaterial3: true,
            scaffoldBackgroundColor: AppConstants.darkBackgroundColor,
            cardTheme: CardThemeData(
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              color: AppConstants.darkSurfaceColor,
            ),
          ),
          home: const AuthGate(),
        );
      },
    );
  }
}
