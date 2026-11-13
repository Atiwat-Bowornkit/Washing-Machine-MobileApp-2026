import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase app
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBZE6MukoIjlOuhom0Omyz0HC1e9b1aLGo',
    appId: '1:771852042578:web:d70b1c8a2e6d0aa5127a8b',
    messagingSenderId: '771852042578',
    projectId: 'test-connect-flutter-6723e',
    authDomain: 'test-connect-flutter-6723e.firebaseapp.com',
    storageBucket: 'test-connect-flutter-6723e.firebasestorage.app',
    measurementId: 'G-40CQBZ2Q77',
  );

  // อัปเดตข้อมูลเป็นของโปรเจกต์ washing-machine-web แล้ว

  // หมายเหตุ: สำหรับ Android/iOS ผมใช้ค่า API Key และ Project ID ชุดเดียวกันกับ Web ให้ก่อนชั่วคราวนะครับ

  // ให้ตรงกับ android/app/google-services.json (โปรเจกต์ washing-machine-web ที่ Android ใช้งานจริง)
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDqYJPedZguAKoUwxl7KOXIUWiliQ67TlU',
    appId: '1:460283264347:android:b2ecb2b36ba867a0eb2e7e',
    messagingSenderId: '460283264347',
    projectId: 'washing-machine-web',
    storageBucket: 'washing-machine-web.firebasestorage.app',
  );

  // ถ้าคุณรันแอปบนมือถือ Android แล้วค้าง แนะนำให้รันคำสั่ง `flutterfire configure` ใน Terminal เพื่อดึงค่า appId ของ Android มาให้ครบถ้วนครับ

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyALNpWWWGLRnGcXjeXEWlhc3jNLYgEAtLc',
    appId: '1:771852042578:ios:35feb5b8b81df7ed127a8b',
    messagingSenderId: '771852042578',
    projectId: 'test-connect-flutter-6723e',
    storageBucket: 'test-connect-flutter-6723e.firebasestorage.app',
    iosBundleId: 'com.example.smartDashboard',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyALNpWWWGLRnGcXjeXEWlhc3jNLYgEAtLc',
    appId: '1:771852042578:ios:35feb5b8b81df7ed127a8b',
    messagingSenderId: '771852042578',
    projectId: 'test-connect-flutter-6723e',
    storageBucket: 'test-connect-flutter-6723e.firebasestorage.app',
    iosBundleId: 'com.example.smartDashboard',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyBZE6MukoIjlOuhom0Omyz0HC1e9b1aLGo',
    appId: '1:771852042578:web:03dd6fc7edb79898127a8b',
    messagingSenderId: '771852042578',
    projectId: 'test-connect-flutter-6723e',
    authDomain: 'test-connect-flutter-6723e.firebaseapp.com',
    storageBucket: 'test-connect-flutter-6723e.firebasestorage.app',
    measurementId: 'G-NZCV2P3605',
  );

}