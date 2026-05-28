import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; 
import 'package:provider/provider.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_stripe/flutter_stripe.dart'; 
import 'package:google_fonts/google_fonts.dart'; 
import 'firebase_options.dart'; 
import 'auth_gate.dart';
import 'notification_service.dart';
import 'app_provider.dart';
import 'constants.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  try {
    await dotenv.load(fileName: ".env");
  } catch (e) {
    debugPrint("⚠️ Warning: Could not load .env file: $e");
  }

  // Stripe Configuration
  final stripeKey = dotenv.get('STRIPE_PUBLISHABLE_KEY', fallback: '');
  if (stripeKey.isNotEmpty) {
    Stripe.publishableKey = stripeKey;
    try {
      await Stripe.instance.applySettings();
    } catch (e) {
      debugPrint("❌ Stripe settings error: $e");
    }
  }

  // Supabase Initialization
  try {
    await Supabase.initialize(
      url: dotenv.get('SUPABASE_URL', fallback: 'https://wiihkergvpvdjchiiklm.supabase.co'),       
      anonKey: dotenv.get('SUPABASE_ANON_KEY', fallback: ''), 
    );
  } catch (e) {
    debugPrint("❌ Supabase Init Error: $e");
  }

  // Firebase Initialization
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (e) {
    debugPrint("⚠️ Firebase Init Error: $e");
  }

  // Notification Service
  try {
    await NotificationService().init(); 
  } catch (e) {
    debugPrint("❌ Notification Init Error: $e");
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
