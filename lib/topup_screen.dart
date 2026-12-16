import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'app_buttons.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'animations.dart';
import 'constants.dart';
import 'hero_kit.dart';
import 'sak_art.dart';
import 'step_stack.dart' show SecondTicker, formatMmss;

/// ขั้นต่ำการเติมเงิน (บาท)
const int _minTopup = 20;

/// อายุ QR (แสดงผลอย่างเดียว — TOPUP_HISTORY ไม่มีฟิลด์หมดอายุ นับจาก created_at)
const Duration _qrLifetime = Duration(minutes: 10);

String _baht(num v) {
  final whole = v.truncate().abs().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  final frac = ((v.abs() - v.abs().truncate()) * 100).round().toString().padLeft(2, '0');
  return '${v < 0 ? '-' : ''}฿$whole.$frac';
}

/// "15 ธ.ค. 69 · 14:32 น." / "15 Dec 2026 · 14:32"
String _dateTimeLabel(DateTime d, AppProvider t) {
  const th = ['ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.', 'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.'];
  const en = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final hm = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  final be = (d.year + 543) % 100;
  return t.translate('${d.day} ${th[d.month - 1]} ${be.toString().padLeft(2, '0')} · $hm น.', '${d.day} ${en[d.month - 1]} ${d.year} · $hm');
}

// =========================================================================
// 20 · เติมเงิน
// =========================================================================
class TopupScreen extends StatefulWidget {
  const TopupScreen({super.key});

  @override
  State<TopupScreen> createState() => _TopupScreenState();
}

class _TopupScreenState extends State<TopupScreen> {
  final User? currentUser = FirebaseAuth.instance.currentUser;
  final TextEditingController _amountController = TextEditingController();
  final FocusNode _amountFocus = FocusNode();
  int _selectedAmount = 0;
  bool _isLoading = false;

  final List<int> _amountOptions = [20, 50, 100, 200, 300, 500];
  late final Stream<DocumentSnapshot> _userStream = FirebaseFirestore.instance.collection('USER').doc(currentUser?.uid).snapshots();

  @override
  void dispose() {
    _amountController.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  Future<void> _processTopup(AppProvider appProvider) async {
    if (_selectedAmount < _minTopup) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(appProvider.translate('เติมขั้นต่ำ ฿$_minTopup', 'Minimum top-up is ฿$_minTopup')),
        backgroundColor: AppConstants.warningColor,
      ));
      return;
    }

    if (currentUser == null) return;

    setState(() => _isLoading = true);

    try {
      // 1. Create a Pending Transaction in Firestore
      // In a real system, the Backend would generate a specific PromptPay QR string or Payload
      final docRef = await FirebaseFirestore.instance.collection('TOPUP_HISTORY').add({
        'User_ID': currentUser!.uid,
        'Topup_amount': _selectedAmount,
        'created_at': Timestamp.now(),
        'Topup_status': 'pending',
        'Topup_method': 'QR PromptPay',
        'Reference_ID': DateTime.now().millisecondsSinceEpoch.toString(),
      });

      if (!mounted) return;
      setState(() => _isLoading = false);

      // 2. หน้า PromptPay (หน้าเต็ม) — ฟังสถานะรายการจนสำเร็จ / ยกเลิก / หมดอายุ
      final result = await Navigator.push<String>(
        context,
        smoothRoute(PromptPayScreen(transactionId: docRef.id, amount: _selectedAmount)),
      );
      if (result == 'renew' && mounted) _processTopup(appProvider);
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'),
          backgroundColor: AppConstants.errorColor,
        ));
      } else {
        _isLoading = false;
      }
    }
  }

  void _selectPreset(int amount) {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedAmount = amount;
      _amountController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Provider.of<AppProvider>(context);
    final tk = context.sak;
    final enabled = _selectedAmount >= _minTopup && !_isLoading;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      behavior: HitTestBehavior.translucent,
      child: HeroPage(
        heroHeight: 272,
        overlap: 40,
        hero: Column(
          children: [
            HeroTopBar(leading: HeroIconButton.back(context), title: t.translate('เติมเงิน', 'Top up')),
            const SizedBox(height: 8),
            Text(t.translate('ยอดเงินปัจจุบัน', 'Current balance'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted)),
            StreamBuilder<DocumentSnapshot>(
              stream: _userStream,
              builder: (context, snapshot) {
                final raw = (snapshot.data?.data() as Map<String, dynamic>?)?['User_balance'] ?? 0;
                final num balance = raw is num ? raw : (num.tryParse(raw.toString()) ?? 0);
                return Column(
                  children: [
                    FittedBox(fit: BoxFit.scaleDown, child: CountdownBig(_baht(balance), fontSize: 48, color: Colors.white)),
                    const SizedBox(height: 8),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: _selectedAmount > 0
                          ? WarmPill(t.translate('หลังเติม ${_baht(balance + _selectedAmount)}', 'After top-up ${_baht(balance + _selectedAmount)}'),
                              key: ValueKey(_selectedAmount))
                          : const SizedBox(height: 30),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
        bottom: BottomCta(children: [
          PrimaryButton(
            label: _selectedAmount > 0
                ? t.translate('เติมเงิน ฿$_selectedAmount', 'Top up ฿$_selectedAmount')
                : t.translate('เลือกจำนวนเงิน', 'Select an amount'),
            busy: _isLoading,
            onPressed: enabled ? () => _processTopup(t) : null,
          ),
        ]),
        children: [
          OverlapCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CardTitle(t.translate('เลือกจำนวนเงิน', 'Select amount')),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.75,
                  children: [for (final a in _amountOptions) _amountTile(a)],
                ),
                const SizedBox(height: 14),
                FieldLabel(t.translate('หรือระบุจำนวนเอง', 'Or enter an amount')),
                TextField(
                  controller: _amountController,
                  focusNode: _amountFocus,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: tk.ink, fontFeatures: AppText.tabular),
                  decoration: InputDecoration(
                    hintText: t.translate('ขั้นต่ำ ฿$_minTopup', 'Minimum ฿$_minTopup'),
                    hintStyle: TextStyle(color: tk.text3, fontWeight: FontWeight.w400, fontSize: 15),
                    suffixIcon: Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: Center(
                        widthFactor: 1,
                        child: Text(t.translate('บาท', 'THB'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: tk.text2)),
                      ),
                    ),
                    errorText: _amountController.text.isNotEmpty && _selectedAmount < _minTopup
                        ? t.translate('เติมขั้นต่ำ ฿$_minTopup', 'Minimum ฿$_minTopup')
                        : null,
                  ),
                  onChanged: (value) => setState(() => _selectedAmount = int.tryParse(value) ?? 0),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 10),
            child: Text(t.translate('ช่องทางชำระเงิน', 'Payment method'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.ink)),
          ),
          SoftCard(
            borderColor: tk.primaryText,
            borderWidth: 2,
            padding: const EdgeInsets.all(14),
            child: Semantics(
              selected: true,
              child: Row(
                children: [
                  const _PromptPayMark(size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('PromptPay', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.ink)),
                        Text(t.translate('สแกนจ่ายผ่านแอปธนาคาร', 'Scan to pay with any banking app'), style: TextStyle(fontSize: 12.5, color: tk.text2)),
                      ],
                    ),
                  ),
                  Icon(Icons.radio_button_checked_rounded, color: tk.primaryText, size: 24),
                ],
              ),
            ),
          ),
        ].animate(interval: 60.ms).fadeIn(duration: 300.ms),
      ),
    );
  }

  Widget _amountTile(int amount) {
    final tk = context.sak;
    final selected = _selectedAmount == amount && _amountController.text.isEmpty;
    return Semantics(
      selected: selected,
      button: true,
      child: PressableScale(
        pressedScale: 0.94,
        child: GestureDetector(
          onTap: () => _selectPreset(amount),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: selected ? tk.soft : tk.surface,
              borderRadius: BorderRadius.circular(AppRadius.button),
              border: Border.all(color: selected ? tk.primaryText : tk.ring, width: selected ? 2 : 1),
            ),
            alignment: Alignment.center,
            child: Text(
              '฿$amount',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: selected ? tk.primaryText : tk.ink, fontFeatures: AppText.tabular),
            ),
          ),
        ),
      ),
    );
  }
}

/// ป้าย PromptPay (สี่เหลี่ยมมนพื้น ink ตัวขาว)
class _PromptPayMark extends StatelessWidget {
  final double size;
  const _PromptPayMark({required this.size});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(size * 0.23)),
        child: const Text('Prompt\nPay',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w700, height: 1.1)),
      );
}

// =========================================================================
// 21 · ชำระเงินผ่าน PromptPay (หน้าเต็ม · ยังใช้ stream TOPUP_HISTORY เดิม)
// =========================================================================
class PromptPayScreen extends StatefulWidget {
  final String transactionId;
  final int amount;
  const PromptPayScreen({super.key, required this.transactionId, required this.amount});

  @override
  State<PromptPayScreen> createState() => _PromptPayScreenState();
}

class _PromptPayScreenState extends State<PromptPayScreen> {
  final User? currentUser = FirebaseAuth.instance.currentUser;
  late final Stream<DocumentSnapshot> _txStream =
      FirebaseFirestore.instance.collection('TOPUP_HISTORY').doc(widget.transactionId).snapshots();
  bool _successHandled = false;
  bool _closing = false;

  String get _qrUrl => 'https://promptpay.io/0812345678/${widget.amount}.png';

  Future<void> _cancel({String? result}) async {
    if (_closing) return;
    _closing = true;
    final nav = Navigator.of(context);
    try {
      await FirebaseFirestore.instance.collection('TOPUP_HISTORY').doc(widget.transactionId).update({'Topup_status': 'cancelled'});
    } catch (e) {
      debugPrint('Error cancelling transaction: $e');
    }
    if (nav.mounted) nav.pop(result);
  }

  Future<void> _saveQr(AppProvider t) async {
    final ok = await launchUrl(Uri.parse(_qrUrl), mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.translate('เปิดรูป QR ไม่ได้', 'Could not open the QR image'))));
    }
  }

  Future<void> _simulatePaymentSuccess(AppProvider appProvider) async {
    if (currentUser == null) return;
    final amount = widget.amount;
    try {
      DocumentReference userRef = FirebaseFirestore.instance.collection('USER').doc(currentUser!.uid);
      DocumentReference topupRef = FirebaseFirestore.instance.collection('TOPUP_HISTORY').doc(widget.transactionId);

      await FirebaseFirestore.instance.runTransaction((transaction) async {
        // 1. Get user balance
        DocumentSnapshot userSnap = await transaction.get(userRef);
        var balanceData = (userSnap.data() as Map<String, dynamic>)['User_balance'] ?? 0;
        int currentBalance = (balanceData is num) ? balanceData.toInt() : (int.tryParse(balanceData.toString()) ?? 0);

        // 2. Update status in TOPUP_HISTORY to success
        transaction.update(topupRef, {'Topup_status': 'success'});

        // 3. Update User_balance
        transaction.update(userRef, {'User_balance': currentBalance + amount});

        // 4. Add Notification
        DocumentReference notifyRef = FirebaseFirestore.instance.collection('USER').doc(currentUser!.uid).collection('NOTIFICATION').doc();

        transaction.set(notifyRef, {
          'title': 'เติมเงินสำเร็จ',
          'subtitle': 'ระบบได้เพิ่มยอดเงินจำนวน ฿$amount เข้าสู่วอลเล็ตของท่านเรียบร้อยแล้ว',
          'created_at': Timestamp.now(),
          'type': 'topup',
          'is_unread': true,
        });
      });

      debugPrint("✅ Simulated payment success and updated balance for transaction: ${widget.transactionId}");
    } catch (e) {
      debugPrint("❌ Error simulating payment success: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: AppConstants.errorColor));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Provider.of<AppProvider>(context);
    final tk = context.sak;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_successHandled) _cancel();
      },
      child: StreamBuilder<DocumentSnapshot>(
        stream: _txStream,
        builder: (context, snapshot) {
          final data = (snapshot.data?.data() as Map<String, dynamic>?) ?? const {};
          final isSuccess = data['Topup_status'] == 'success';
          final created = (data['created_at'] as Timestamp?)?.toDate();
          final expiresAt = created?.add(_qrLifetime);

          // ระบบ/เดโมยืนยันสำเร็จ → ไปหน้าเติมเงินสำเร็จ
          if (isSuccess && !_successHandled) {
            _successHandled = true;
            HapticFeedback.mediumImpact();
            Future.delayed(const Duration(milliseconds: 700), () {
              if (!context.mounted) return;
              Navigator.pushReplacement(
                context,
                smoothRoute(TopupSuccessScreen(
                  amount: widget.amount,
                  transactionId: widget.transactionId,
                  method: (data['Topup_method'] as String?) ?? 'PromptPay',
                  at: created ?? DateTime.now(),
                )),
              );
            });
          }

          return SecondTicker(
            until: expiresAt,
            builder: (context, now) {
              final expired = !isSuccess && expiresAt != null && !now.isBefore(expiresAt);
              final left = expiresAt == null ? null : expiresAt.difference(now);
              return HeroPage(
                heroHeight: 250,
                overlap: 40,
                hero: Column(
                  children: [
                    HeroTopBar(
                      leading: HeroIconButton.close(context, onTap: () => _cancel()),
                      title: t.translate('ชำระเงินผ่าน PromptPay', 'Pay with PromptPay'),
                    ),
                    const SizedBox(height: 6),
                    Text(t.translate('ยอดชำระ', 'Amount'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted)),
                    CountdownBig(_baht(widget.amount), fontSize: 48, color: Colors.white),
                    const SizedBox(height: 2),
                    if (left != null)
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: expired ? t.translate('QR หมดอายุแล้ว', 'QR expired') : t.translate('QR หมดอายุใน ', 'QR expires in ')),
                          if (!expired)
                            TextSpan(
                              text: formatMmss(left.inSeconds),
                              style: const TextStyle(color: AppColors.warm, fontWeight: FontWeight.w700, fontFeatures: AppText.tabular),
                            ),
                        ]),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted),
                      ),
                  ],
                ),
                bottom: BottomCta(children: [
                  if (expired)
                    PrimaryButton(label: t.translate('สร้าง QR ใหม่', 'New QR code'), icon: Icons.refresh_rounded, onPressed: () => _cancel(result: 'renew'))
                  else ...[
                    if (AppConstants.demoMode)
                      PrimaryButton(
                        label: t.translate('จำลองชำระเงินสำเร็จ', 'Simulate payment'),
                        onPressed: isSuccess ? null : () => _simulatePaymentSuccess(t),
                      ),
                    OutlineCtaButton(
                      label: t.translate('บันทึก QR ลงเครื่อง', 'Save QR to phone'),
                      icon: Icons.download_rounded,
                      onPressed: isSuccess ? null : () => _saveQr(t),
                    ),
                  ],
                  TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(44, 44), foregroundColor: tk.primaryText),
                    onPressed: isSuccess ? null : () => _cancel(),
                    child: Text(t.translate('ยกเลิก', 'Cancel'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ]),
                children: [
                  OverlapCard(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                          decoration: BoxDecoration(
                            color: Colors.white, // QR ต้องอยู่บนพื้นขาวเสมอ (ทั้งโหมดมืด)
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: isSuccess ? AppColors.success : AppColors.divider, width: isSuccess ? 2 : 1),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('PromptPay', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.ink)),
                              const SizedBox(height: 6),
                              Stack(
                                alignment: Alignment.center,
                                children: [
                                  AnimatedOpacity(
                                    duration: const Duration(milliseconds: 300),
                                    opacity: isSuccess || expired ? 0.12 : 1.0,
                                    child: Image.network(
                                      // Real-looking PromptPay Mock QR (Using promptpay.io API for better visual)
                                      _qrUrl,
                                      width: 200,
                                      height: 200,
                                      errorBuilder: (c, e, s) => const SizedBox(
                                        width: 200,
                                        height: 200,
                                        child: Icon(Icons.qr_code_2, size: 96, color: AppColors.text3),
                                      ),
                                    ),
                                  ),
                                  if (isSuccess)
                                    const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 72)
                                        .animate()
                                        .scale(begin: const Offset(0.4, 0.4), duration: 450.ms, curve: Curves.easeOutBack),
                                  if (expired) const Icon(Icons.timer_off_outlined, color: AppColors.text3, size: 56),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(t.translate('สแกน QR ด้วยแอปธนาคารของคุณ', 'Scan the QR with your banking app'),
                            textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.ink)),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(color: tk.soft, borderRadius: BorderRadius.circular(14)),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (isSuccess)
                                Icon(Icons.check_rounded, size: 16, color: tk.onSoft)
                              else if (!expired)
                                SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.8, color: tk.onSoft)),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  isSuccess
                                      ? t.translate('ชำระเงินสำเร็จ', 'Payment received')
                                      : expired
                                          ? t.translate('QR หมดอายุ กดสร้าง QR ใหม่', 'QR expired — create a new one')
                                          : t.translate('กำลังรอยืนยันการชำระเงิน', 'Waiting for payment confirmation'),
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: tk.onSoft),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

// =========================================================================
// 22 · เติมเงินสำเร็จ
// =========================================================================
class TopupSuccessScreen extends StatelessWidget {
  final int amount;
  final String transactionId;
  final String method;
  final DateTime at;
  const TopupSuccessScreen({super.key, required this.amount, required this.transactionId, required this.method, required this.at});

  @override
  Widget build(BuildContext context) {
    final t = Provider.of<AppProvider>(context);
    final tk = context.sak;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    Widget row(String label, Widget value, {bool last = false}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: tk.divider, style: BorderStyle.solid))),
          child: Row(
            children: [
              Text(label, style: TextStyle(fontSize: 13, color: tk.text2)),
              const Spacer(),
              DefaultTextStyle.merge(
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.ink, fontFeatures: AppText.tabular),
                child: value,
              ),
            ],
          ),
        );
    final ref = transactionId.length >= 6 ? transactionId.substring(0, 6).toUpperCase() : transactionId.toUpperCase();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).popUntil((r) => r.isFirst);
      },
      child: HeroPage(
        heroHeight: 430,
        overlap: 48,
        hero: Column(
          children: [
            HeroTopBar(
              trailing: HeroIconButton.close(context, onTap: () => Navigator.of(context).popUntil((r) => r.isFirst)),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: 150,
              height: 150,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Mascot(pose: MascotPose.happy, size: 150, semanticLabel: t.translate('แรคคูนดีใจ', 'Happy raccoon')),
                  Positioned(
                    right: -8,
                    top: 4,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(color: AppColors.warm, shape: BoxShape.circle, border: Border.all(color: AppColors.primary, width: 4)),
                      child: const Icon(Icons.check_rounded, color: AppColors.onWarm, size: 26),
                    ).animate().scale(begin: const Offset(0.4, 0.4), duration: 450.ms, curve: Curves.easeOutBack),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(t.translate('เติมเงินสำเร็จ', 'Top-up successful'),
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 6),
            Text(t.translate('เพิ่ม ฿$amount เข้ากระเป๋าแล้ว', '฿$amount added to your wallet'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted)),
          ],
        ),
        bottom: BottomCta(children: [
          PrimaryButton(label: t.translate('กลับสู่หน้าหลัก', 'Back to home'), onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst)),
        ]),
        children: [
          OverlapCard(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            child: Column(
              children: [
                row(t.translate('ยอดเติม', 'Amount'), Text(_baht(amount))),
                row(
                  t.translate('ยอดเงินคงเหลือ', 'Balance'),
                  StreamBuilder<DocumentSnapshot>(
                    stream: FirebaseFirestore.instance.collection('USER').doc(uid).snapshots(),
                    builder: (context, snap) {
                      final raw = (snap.data?.data() as Map<String, dynamic>?)?['User_balance'];
                      final b = raw is num ? raw : num.tryParse(raw?.toString() ?? '');
                      return Text(b == null ? '-' : _baht(b));
                    },
                  ),
                ),
                row(t.translate('ช่องทาง', 'Method'), Text(method.contains('PromptPay') ? 'PromptPay' : method)),
                row(t.translate('รหัสอ้างอิง', 'Reference'), Text('TXN-$ref')),
                row(t.translate('เวลาที่ทำรายการ', 'Time'), Text(_dateTimeLabel(at, t)), last: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
