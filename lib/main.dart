import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'splash_screen.dart';
import 'app_provider.dart';
import 'app_theme.dart';

/// เริ่มวาดหน้าจอทันที แล้วค่อยโหลด Firebase / Supabase / Stripe / แจ้งเตือน
/// ระหว่างแสดงหน้า Loading (ดู SplashScreen + AppInitializer)
void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
          theme: buildAppTheme(Brightness.light),
          darkTheme: buildAppTheme(Brightness.dark),
          home: const SplashScreen(),
        );
      },
    );
  }
}
