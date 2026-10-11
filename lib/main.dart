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
          theme: _buildTheme(Brightness.light),
          darkTheme: _buildTheme(Brightness.dark),
          home: const AuthGate(),
        );
      },
    );
  }
}

ThemeData _buildTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final surface = isDark ? AppConstants.darkSurfaceColor : AppConstants.surfaceColor;
  final border = isDark ? AppConstants.borderDark : AppConstants.borderLight;
  final base = ThemeData(brightness: brightness, useMaterial3: true);
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppConstants.buttonRadius));
  const buttonPadding = EdgeInsets.symmetric(horizontal: 18, vertical: 14);
  const buttonText = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);

  return base.copyWith(
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppConstants.primaryColor,
      primary: AppConstants.primaryColor,
      surface: surface,
      brightness: brightness,
    ),
    scaffoldBackgroundColor: isDark ? AppConstants.darkBackgroundColor : AppConstants.backgroundColor,
    cardColor: surface,
    dividerColor: border,
    textTheme: GoogleFonts.ibmPlexSansThaiTextTheme(base.textTheme),
    splashFactory: InkSparkle.splashFactory,
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        side: BorderSide(color: border),
      ),
    ),
    dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: Colors.transparent,
      centerTitle: true,
      titleTextStyle: GoogleFonts.ibmPlexSansThai(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: isDark ? Colors.white : AppConstants.ink,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        elevation: 0,
        backgroundColor: AppConstants.primaryColor,
        foregroundColor: Colors.white,
        padding: buttonPadding,
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(padding: buttonPadding, shape: buttonShape, textStyle: buttonText),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        padding: buttonPadding,
        shape: buttonShape,
        textStyle: buttonText,
        side: BorderSide(color: border),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: buttonShape, textStyle: buttonText),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
        borderSide: const BorderSide(color: AppConstants.primaryColor, width: 1.5),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppConstants.buttonRadius)),
    ),
  );
}
