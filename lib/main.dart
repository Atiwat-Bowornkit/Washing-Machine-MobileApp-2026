import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; 
import 'package:provider/provider.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_stripe/flutter_stripe.dart'; 
import 'package:google_fonts/google_fonts.dart'; 
import 'firebase_options.dart'; 
import 'auth_screens.dart';
import 'auth_gate.dart';
import 'notification_service.dart';
import 'app_provider.dart';
import 'constants.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  print("🚀 Starting App Initialization...");
  
  try {
    await dotenv.load(fileName: ".env");
    print("🌍 Environment Variables loaded successfully");
  } catch (e) {
    print("⚠️ Warning: Could not load .env file: $e");
  }

  // 🌟 ตั้งค่า Stripe Publishable Key
  final stripeKey = dotenv.get('STRIPE_PUBLISHABLE_KEY', fallback: '');
  if (stripeKey.isNotEmpty) {
    Stripe.publishableKey = stripeKey;
    print("💳 Stripe Key configured");
    // เราจะยังไม่เรียก applySettings ที่นี่เพื่อดูว่าแอปยังค้างไหม
  }

  try {
    await Supabase.initialize(
      url: dotenv.get('SUPABASE_URL', fallback: 'https://wiihkergvpvdjchiiklm.supabase.co'),       
      anonKey: dotenv.get('SUPABASE_ANON_KEY', fallback: ''), 
    );
    print("🔥 Supabase Initialized");
  } catch (e) {
    print("❌ Supabase Init Error: $e");
  }

  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    print("✅ Firebase เชื่อมต่อสำเร็จ!");
  } catch (e) {
    print("⚠️ Firebase Init Error: $e");
  }

  try {
    await NotificationService().init(); 
    print("🔔 ระบบแจ้งเตือนพร้อมทำงาน!");
  } catch (e) {
    print("❌ Notification Init Error: $e");
  }

  print("🏁 Initialization Complete. Running App...");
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
            textTheme: GoogleFonts.kanitTextTheme(ThemeData.light().textTheme),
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
            textTheme: GoogleFonts.kanitTextTheme(ThemeData.dark().textTheme),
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
