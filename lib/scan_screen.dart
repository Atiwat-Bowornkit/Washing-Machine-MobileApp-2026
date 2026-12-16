import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'wash_screen.dart';
import 'washer_access.dart';
import 'manual_entry_screen.dart';
import 'constants.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'hero_kit.dart';
import 'sak_art.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> with SingleTickerProviderStateMixin {
  bool _isScanned = false;
  MobileScannerController cameraController = MobileScannerController();
  late final AnimationController _line = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat(reverse: true);

  @override
  void dispose() {
    _line.dispose();
    cameraController.dispose();
    super.dispose();
  }

  Future<void> _processQR(String code, AppProvider appProvider) async {
    if (_isScanned) return;
    setState(() => _isScanned = true);

    try {
      DocumentSnapshot doc = await FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(code).get();
      
      if (doc.exists) {
        var data = doc.data() as Map<String, dynamic>;
        
        // 🚀 MAINTENANCE CHECK
        if (AppConstants.washerStatusOf(data['Washer_status']) == AppConstants.washerMaintenance) {
          _showError(appProvider.translate('เครื่องนี้กำลังปิดปรับปรุง ไม่สามารถใช้งานได้', 'This machine is under maintenance and cannot be used'));
          return;
        }

        // 🚀 OFFLINE DETECTION
        Timestamp? lastSeen = data['Washer_last_seen'];
        if (lastSeen != null) {
          final diff = DateTime.now().difference(lastSeen.toDate());
          if (diff.inMinutes >= AppConstants.offlineThresholdMinutes) {
            _showError(appProvider.translate('เครื่องนี้ขาดการเชื่อมต่อ (Offline)', 'This machine is offline'));
            return;
          }
        }

        // 👥 มีคิวอยู่และไม่ใช่คิวของเรา → แจ้ง แล้วกลับหน้าหลัก
        if (!mounted) return;
        final allowed = await checkQueueAccess(context, doc.id, data['Washer_name'] ?? 'เครื่องซักผ้า', appProvider);
        if (!allowed) return;

        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => WashScreen(
                washerId: doc.id,
                dormitoryId: data['Dormitory_ID'] ?? '',
                washerName: data['Washer_name'] ?? 'Machine',
                location: data['Washer_location'] ?? '',
                price: int.tryParse(data['Washer_price']?.toString() ?? '40') ?? 40,
                initialStatus: AppConstants.washerStatusOf(data['Washer_status']),
                initialFinishTime: data['Washer_finish_time'],
              ),
            ),
          );
        }
      } else {
        _showError(appProvider.translate('ไม่พบข้อมูลเครื่องซักผ้านี้', 'Machine data not found'));
      }
    } catch (e) {
      _showError(appProvider.translate('เกิดข้อผิดพลาด: $e', 'An error occurred: $e'));
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), backgroundColor: AppConstants.errorColor));
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _isScanned = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final tk = context.sak;
    final top = MediaQuery.paddingOf(context).top;
    const frame = 240.0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            Positioned.fill(
              child: MobileScanner(
                controller: cameraController,
                onDetect: (capture) {
                  final List<Barcode> barcodes = capture.barcodes;
                  for (final barcode in barcodes) {
                    if (barcode.rawValue != null) {
                      _processQR(barcode.rawValue!, appProvider);
                    }
                  }
                },
              ),
            ),
            // ไล่เงามืดบน-ล่าง ให้ตัวอักษรอ่านออกบนภาพกล้องทุกแบบ
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black.withValues(alpha: 0.55), Colors.black.withValues(alpha: 0.15), Colors.black.withValues(alpha: 0.6)],
                    ),
                  ),
                ),
              ),
            ),
            // แถบบน: ย้อนกลับ · สแกน QR Code · ไฟฉาย
            Positioned(
              top: top + 16,
              left: 20,
              right: 20,
              child: HeroTopBar(
                leading: HeroIconButton.back(context),
                title: appProvider.translate('สแกน QR Code', 'Scan QR Code'),
                trailing: ValueListenableBuilder<MobileScannerState>(
                  valueListenable: cameraController,
                  builder: (context, state, child) {
                    final on = state.torchState == TorchState.on;
                    return HeroIconButton(
                      on ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                      tooltip: on ? appProvider.translate('ปิดไฟฉาย', 'Torch off') : appProvider.translate('เปิดไฟฉาย', 'Torch on'),
                      onTap: () => cameraController.toggleTorch(),
                    );
                  },
                ),
              ),
            ),
            // กรอบสแกน 240 มุมเหลือง + เส้นสแกน
            Align(
              alignment: const Alignment(0, -0.25),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: frame,
                    height: frame,
                    child: Stack(
                      children: [
                        const Positioned.fill(child: CustomPaint(painter: _CornerPainter(AppColors.warm))),
                        Positioned.fill(
                          child: AnimatedBuilder(
                            animation: _line,
                            builder: (_, _) => Padding(
                              padding: EdgeInsets.fromLTRB(20, 24 + (frame - 48) * Curves.easeInOut.transform(_line.value), 20, 0),
                              child: Align(
                                alignment: Alignment.topCenter,
                                child: SizedBox(
                                  width: double.infinity,
                                  height: 3,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: AppColors.warm,
                                      borderRadius: BorderRadius.circular(2),
                                      boxShadow: [BoxShadow(color: AppColors.warm.withValues(alpha: 0.6), blurRadius: 12, spreadRadius: 1)],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    appProvider.translate('วาง QR Code ให้อยู่ในกรอบ', 'Align the QR code within the frame'),
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    appProvider.translate('QR อยู่ที่สติกเกอร์หน้าเครื่องซักผ้า', 'The QR is on the sticker on the machine'),
                    style: const TextStyle(color: AppColors.onPrimaryMuted, fontSize: 13),
                  ),
                ],
              ),
            ),
            // bottom sheet "สแกนไม่ได้?"
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + MediaQuery.paddingOf(context).bottom),
                decoration: BoxDecoration(color: tk.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(width: 40, height: 4, decoration: BoxDecoration(color: tk.ring, borderRadius: BorderRadius.circular(2))),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        SakArt.tagCode(size: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(appProvider.translate('สแกนไม่ได้?', "Can't scan?"),
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.ink)),
                              Text(appProvider.translate('พิมพ์รหัสที่อยู่ใต้ QR แทนได้', 'Type the code under the QR instead'),
                                  style: TextStyle(fontSize: 13, color: tk.text2)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    OutlineCtaButton(
                      label: appProvider.translate('กรอกรหัสเครื่องเอง', 'Enter machine code'),
                      icon: Icons.keyboard_outlined,
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const ManualEntryScreen())),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// มุมกรอบสแกน 4 มุม (เส้นหนา หัวมน)
class _CornerPainter extends CustomPainter {
  final Color color;
  const _CornerPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    const len = 34.0;
    const r = 18.0;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    final w = size.width, h = size.height;
    // บนซ้าย
    canvas.drawPath(Path()..moveTo(0, len)..lineTo(0, r)..arcToPoint(const Offset(r, 0), radius: const Radius.circular(r))..lineTo(len, 0), p);
    // บนขวา
    canvas.drawPath(Path()..moveTo(w - len, 0)..lineTo(w - r, 0)..arcToPoint(Offset(w, r), radius: const Radius.circular(r))..lineTo(w, len), p);
    // ล่างขวา
    canvas.drawPath(Path()..moveTo(w, h - len)..lineTo(w, h - r)..arcToPoint(Offset(w - r, h), radius: const Radius.circular(r))..lineTo(w - len, h), p);
    // ล่างซ้าย
    canvas.drawPath(Path()..moveTo(len, h)..lineTo(r, h)..arcToPoint(Offset(0, h - r), radius: const Radius.circular(r))..lineTo(0, h - len), p);
  }

  @override
  bool shouldRepaint(_CornerPainter old) => old.color != color;
}
