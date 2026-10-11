import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'app_provider.dart';
import 'animations.dart';
import 'constants.dart';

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

  final List<int> _amountOptions = [50, 100, 200, 500, 1000];

  @override
  void dispose() {
    _amountController.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  Future<void> _processTopup(AppProvider appProvider) async {
    if (_selectedAmount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(appProvider.translate('กรุณาเลือกจำนวนเงินที่ต้องการเติม', 'Please select an amount to top up')), 
        backgroundColor: Colors.orange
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
        'Topup_timestamp': Timestamp.now(),
        'Topup_status': 'pending', 
        'Topup_method': 'QR PromptPay',
        'Reference_ID': DateTime.now().millisecondsSinceEpoch.toString(),
      });

      setState(() => _isLoading = false);

      // 2. Show QR Code and start listening for status change
      if (mounted) {
        _showQRCodeDialog(appProvider, docRef.id);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'),
          backgroundColor: Colors.red,
        ));
      } else {
        _isLoading = false;
      }
    }
  }

  void _showQRCodeDialog(AppProvider appProvider, String transactionId) {
    bool successHandled = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false, // Prevent accidental close while waiting
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance.collection('TOPUP_HISTORY').doc(transactionId).snapshots(),
          builder: (context, snapshot) {
            bool isSuccess = false;
            if (snapshot.hasData && snapshot.data!.exists) {
              var data = snapshot.data!.data() as Map<String, dynamic>;
              isSuccess = data['Topup_status'] == 'success';
            }

            // If backend updates status to success, automatically close and show success dialog
            if (isSuccess && !successHandled) {
              successHandled = true;
              HapticFeedback.mediumImpact();
              Future.delayed(const Duration(milliseconds: 1000), () {
                if (context.mounted && Navigator.canPop(context)) {
                  Navigator.pop(context);
                  _showSuccessDialog(appProvider);
                }
              });
            }

            final border = AppConstants.borderOf(context);

            return Container(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.of(context).padding.bottom),
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(color: border, borderRadius: BorderRadius.circular(2)),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    appProvider.translate('ชำระเงินผ่าน PromptPay', 'Pay with PromptPay'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    appProvider.translate('สแกน QR ด้วยแอปธนาคารของคุณ', 'Scan with your banking app'),
                    style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13.5),
                  ),
                  const SizedBox(height: 20),

                  // QR Section
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppConstants.cardRadius),
                      border: Border.all(color: isSuccess ? AppConstants.successColor : AppConstants.borderLight, width: isSuccess ? 2 : 1),
                    ),
                    child: Column(
                      children: [
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            AnimatedOpacity(
                              duration: const Duration(milliseconds: 300),
                              opacity: isSuccess ? 0.1 : 1.0,
                              child: Image.network(
                                // Real-looking PromptPay Mock QR (Using promptpay.io API for better visual)
                                'https://promptpay.io/0812345678/$_selectedAmount.png',
                                width: 200,
                                height: 200,
                                errorBuilder: (c, e, s) => Container(
                                  width: 200,
                                  height: 200,
                                  color: AppConstants.backgroundColor,
                                  child: const Icon(Icons.qr_code_2, size: 96, color: AppConstants.offlineColor),
                                ),
                              ),
                            ),
                            if (isSuccess)
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.check_circle_rounded, color: AppConstants.successColor, size: 64)
                                      .animate()
                                      .scale(begin: const Offset(0.4, 0.4), duration: 450.ms, curve: Curves.easeOutBack),
                                  const SizedBox(height: 8),
                                  Text(
                                    appProvider.translate('ชำระเงินสำเร็จ', 'Payment received'),
                                    style: const TextStyle(color: AppConstants.successColor, fontWeight: FontWeight.w600, fontSize: 16),
                                  ).animate().fadeIn(delay: 150.ms),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Divider(color: AppConstants.borderLight, height: 1),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Text(
                              appProvider.translate('ยอดชำระ', 'Amount'),
                              style: const TextStyle(color: AppConstants.offlineColor, fontSize: 13),
                            ),
                            const Spacer(),
                            Text(
                              '฿$_selectedAmount.00',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                                color: AppConstants.ink,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: isSuccess
                        ? const SizedBox(height: 20)
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 1.5, color: AppConstants.primaryColor),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                appProvider.translate('กำลังรอยืนยันการชำระเงิน', 'Waiting for payment confirmation'),
                                style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13.5),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: isSuccess ? null : () async {
                            Navigator.pop(context);
                            try {
                              await FirebaseFirestore.instance.collection('TOPUP_HISTORY').doc(transactionId).update({
                                'Topup_status': 'cancelled',
                              });
                            } catch (e) {
                              debugPrint('Error cancelling transaction: $e');
                            }
                          },
                          style: OutlinedButton.styleFrom(foregroundColor: AppConstants.errorColor),
                          child: Text(appProvider.translate('ยกเลิก', 'Cancel')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: isSuccess ? null : () => _simulatePaymentSuccess(transactionId, appProvider),
                          child: Text(appProvider.translate('จำลองชำระเงินสำเร็จ', 'Simulate payment')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _simulatePaymentSuccess(String transactionId, AppProvider appProvider) async {
    if (currentUser == null) return;
    
    try {
      DocumentReference userRef = FirebaseFirestore.instance.collection('USER').doc(currentUser!.uid);
      DocumentReference topupRef = FirebaseFirestore.instance.collection('TOPUP_HISTORY').doc(transactionId);
      
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        // 1. Get user balance
        DocumentSnapshot userSnap = await transaction.get(userRef);
        var balanceData = (userSnap.data() as Map<String, dynamic>)['User_balance'] ?? 0;
        int currentBalance = (balanceData is num) ? balanceData.toInt() : (int.tryParse(balanceData.toString()) ?? 0);
        
        // 2. Update status in TOPUP_HISTORY to success
        transaction.update(topupRef, {'Topup_status': 'success'});
        
        // 3. Update User_balance
        transaction.update(userRef, {'User_balance': currentBalance + _selectedAmount});
        
        // 4. Add Notification
        DocumentReference notifyRef = FirebaseFirestore.instance
            .collection('USER')
            .doc(currentUser!.uid)
            .collection('NOTIFICATION')
            .doc();
            
        transaction.set(notifyRef, {
          'title': 'เติมเงินสำเร็จ',
          'subtitle': 'ระบบได้เพิ่มยอดเงินจำนวน ฿$_selectedAmount เข้าสู่วอลเล็ตของท่านเรียบร้อยแล้ว',
          'timestamp': Timestamp.now(),
          'type': 'topup',
          'is_unread': true,
        });
      });
      
      debugPrint("✅ Simulated payment success and updated balance for transaction: $transactionId");
    } catch (e) {
      debugPrint("❌ Error simulating payment success: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'),
          backgroundColor: Colors.red,
        ));
      }
    }
  }

  Future<void> _updateUserBalance(AppProvider appProvider) async {
    // This is no longer called by the UI Timer.
    // In a real system, the balance is updated by a Cloud Function (Backend).
    // For this prototype, if the status is success, we assume balance is already updated by backend.
    // We just need to refresh UI.
    setState(() {});
  }

  void _showSuccessDialog(AppProvider appProvider) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppConstants.cardRadius)),
        contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: AppConstants.successColor.withOpacity(0.12), shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, color: AppConstants.successColor, size: 36),
            ).animate().scale(begin: const Offset(0.5, 0.5), duration: 450.ms, curve: Curves.easeOutBack),
            const SizedBox(height: 16),
            Text(
              appProvider.translate('เติมเงินสำเร็จ', 'Top-up Successful'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              appProvider.translate('เพิ่ม ฿$_selectedAmount เข้ากระเป๋าแล้ว', '฿$_selectedAmount has been added to your wallet'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).hintColor, fontSize: 14),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.pop(context);
                },
                child: Text(appProvider.translate('กลับสู่หน้าหลัก', 'Back to Home')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _selectPreset(int amount) {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedAmount = amount;
      _amountController.text = amount.toString();
    });
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(appProvider.translate('เติมเงิน', 'Top-up')),
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.translucent,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            _buildCurrentBalance(appProvider).animate().fadeIn(duration: 300.ms),
            _buildSectionLabel(appProvider.translate('เลือกจำนวนเงิน', 'Select Amount')),
            _buildAmountGrid(appProvider).animate().fadeIn(duration: 300.ms, delay: 80.ms),
            _buildSectionLabel(appProvider.translate('หรือระบุจำนวนเอง', 'Or enter an amount')),
            _buildCustomAmountField(appProvider).animate().fadeIn(duration: 300.ms, delay: 140.ms),
            _buildSectionLabel(appProvider.translate('ช่องทางชำระเงิน', 'Payment Method')),
            _buildPaymentMethod(appProvider).animate().fadeIn(duration: 300.ms, delay: 200.ms),
          ],
        ),
      ),
      bottomNavigationBar: _buildConfirmButton(appProvider),
    );
  }

  Widget _buildSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
      child: Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
    );
  }

  Widget _buildCurrentBalance(AppProvider appProvider) {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('USER').doc(currentUser?.uid).snapshots(),
      builder: (context, snapshot) {
        int balance = 0;
        if (snapshot.hasData && snapshot.data!.exists) {
          var data = snapshot.data!.data() as Map<String, dynamic>;
          final raw = data['User_balance'] ?? 0;
          balance = raw is num ? raw.toInt() : (int.tryParse(raw.toString()) ?? 0);
        }

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(AppConstants.cardRadius),
            border: Border.all(color: AppConstants.borderOf(context)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      appProvider.translate('ยอดเงินปัจจุบัน', 'Current Balance'),
                      style: TextStyle(fontSize: 13, color: Theme.of(context).hintColor),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '฿$balance',
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ],
                ),
              ),
              // แสดงยอดหลังเติม เมื่อเลือกจำนวนเงินแล้ว
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(begin: const Offset(0.1, 0), end: Offset.zero).animate(animation),
                    child: child,
                  ),
                ),
                child: _selectedAmount > 0
                    ? Column(
                        key: ValueKey(_selectedAmount),
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            appProvider.translate('หลังเติม', 'After top-up'),
                            style: TextStyle(fontSize: 13, color: Theme.of(context).hintColor),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '฿${balance + _selectedAmount}',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: AppConstants.primaryColor,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      )
                    : const SizedBox.shrink(key: ValueKey(0)),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAmountGrid(AppProvider appProvider) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.7,
      children: [
        for (final amount in _amountOptions) _buildAmountTile(amount),
        _buildOtherAmountTile(appProvider),
      ],
    );
  }

  Widget _buildAmountTile(int amount) {
    final isSelected = _selectedAmount == amount;
    final border = AppConstants.borderOf(context);

    return PressableScale(
      pressedScale: 0.94,
      child: GestureDetector(
        onTap: () => _selectPreset(amount),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: isSelected ? AppConstants.primaryColor.withOpacity(0.08) : Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
            border: Border.all(color: isSelected ? AppConstants.primaryColor : border, width: isSelected ? 1.5 : 1),
          ),
          alignment: Alignment.center,
          child: Text(
            '฿$amount',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: isSelected ? AppConstants.primaryColor : Theme.of(context).textTheme.bodyLarge?.color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOtherAmountTile(AppProvider appProvider) {
    final isCustom = _selectedAmount > 0 && !_amountOptions.contains(_selectedAmount);

    return PressableScale(
      pressedScale: 0.94,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          _amountFocus.requestFocus();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: isCustom ? AppConstants.primaryColor.withOpacity(0.08) : Colors.transparent,
            borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
            border: Border.all(
              color: isCustom ? AppConstants.primaryColor : AppConstants.borderOf(context),
              width: isCustom ? 1.5 : 1,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            appProvider.translate('ระบุเอง', 'Custom'),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: isCustom ? AppConstants.primaryColor : Theme.of(context).hintColor,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCustomAmountField(AppProvider appProvider) {
    return TextField(
      controller: _amountController,
      focusNode: _amountFocus,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]),
      decoration: InputDecoration(
        hintText: '0',
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: 16, right: 8),
          child: Text('฿', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Theme.of(context).hintColor)),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        suffixIcon: _amountController.text.isNotEmpty
            ? IconButton(
                icon: Icon(Icons.close_rounded, size: 18, color: Theme.of(context).hintColor),
                onPressed: () => setState(() {
                  _amountController.clear();
                  _selectedAmount = 0;
                }),
              )
            : null,
      ),
      onChanged: (value) {
        setState(() {
          _selectedAmount = int.tryParse(value) ?? 0;
        });
      },
    );
  }

  Widget _buildPaymentMethod(AppProvider appProvider) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(color: AppConstants.primaryColor, width: 1.5),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFF113566),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.qr_code_2_rounded, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('PromptPay', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                Text(
                  appProvider.translate('สแกนจ่ายผ่านแอปธนาคาร', 'Scan to pay with any banking app'),
                  style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
                ),
              ],
            ),
          ),
          const Icon(Icons.check_circle_rounded, color: AppConstants.primaryColor, size: 20),
        ],
      ),
    );
  }

  Widget _buildConfirmButton(AppProvider appProvider) {
    final enabled = _selectedAmount > 0 && !_isLoading;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(top: BorderSide(color: AppConstants.borderOf(context))),
      ),
      child: PressableScale(
        enabled: enabled,
        pressedScale: 0.97,
        child: SizedBox(
          height: 52,
          child: ElevatedButton(
            onPressed: enabled ? () => _processTopup(appProvider) : null,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: _isLoading
                  ? const SizedBox(
                      key: ValueKey('loading'),
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(
                      _selectedAmount > 0
                          ? '${appProvider.translate('เติมเงิน', 'Top up')} ฿$_selectedAmount'
                          : appProvider.translate('เลือกจำนวนเงิน', 'Select an amount'),
                      key: ValueKey(_selectedAmount),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
