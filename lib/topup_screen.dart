import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'app_provider.dart';

class TopupScreen extends StatefulWidget {
  const TopupScreen({super.key});

  @override
  State<TopupScreen> createState() => _TopupScreenState();
}

class _TopupScreenState extends State<TopupScreen> {
  final User? currentUser = FirebaseAuth.instance.currentUser;
  final TextEditingController _amountController = TextEditingController();
  int _selectedAmount = 0; 
  bool _isLoading = false;

  final List<int> _amountOptions = [50, 100, 200, 500, 1000];

  @override
  void dispose() {
    _amountController.dispose();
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
            if (isSuccess) {
              Future.delayed(const Duration(milliseconds: 1000), () {
                if (context.mounted) {
                  if (Navigator.canPop(context)) {
                    Navigator.pop(context);
                    _showSuccessDialog(appProvider);
                  }
                }
              });
            }

            return Container(
              padding: const EdgeInsets.all(25),
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 50,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.grey.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 25),
                  Text(
                    appProvider.translate('ชำระเงินผ่าน QR Code', 'Pay via QR Code'),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    appProvider.translate('สแกน QR Code ด้านล่างเพื่อชำระเงิน', 'Scan the QR code below to pay'),
                    style: TextStyle(color: Theme.of(context).hintColor),
                  ),
                  const SizedBox(height: 30),
                  
                  // QR Section
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isSuccess ? Colors.green : Colors.blue.shade100, 
                        width: 2
                      ),
                    ),
                    child: Column(
                      children: [
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            Opacity(
                              opacity: isSuccess ? 0.2 : 1.0,
                              child: Image.network(
                                // Real-looking PromptPay Mock QR (Using promptpay.io API for better visual)
                                'https://promptpay.io/0812345678/$_selectedAmount.png',
                                width: 220,
                                height: 220,
                                errorBuilder: (c, e, s) => Container(
                                  width: 220,
                                  height: 220,
                                  color: Colors.grey.shade100,
                                  child: const Icon(Icons.qr_code_2, size: 100, color: Colors.grey),
                                ),
                              ),
                            ),
                            if (isSuccess)
                              const Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.check_circle_rounded, color: Colors.green, size: 80),
                                  SizedBox(height: 10),
                                  Text('ชำระเงินสำเร็จ', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 18)),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 15),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Image.network('https://upload.wikimedia.org/wikipedia/commons/c/c5/PromptPay-logo.png', height: 30, errorBuilder: (c, e, s) => const Icon(Icons.payment)),
                            const SizedBox(width: 10),
                            Text(
                              '฿$_selectedAmount.00',
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF162B55)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 30),
                  
                  if (!isSuccess) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.blue),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          appProvider.translate('กำลังรอระบบยืนยันยอดเงิน...', 'Waiting for payment confirmation...'),
                          style: const TextStyle(fontWeight: FontWeight.w500, color: Colors.blue),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                      ),
                      onPressed: () => _simulatePaymentSuccess(transactionId, appProvider),
                      icon: const Icon(Icons.check_circle_outline_rounded),
                      label: Text(appProvider.translate('จำลองการชำระเงินสำเร็จ', 'Simulate Payment Success')),
                    ),
                  ],
                  
                  const SizedBox(height: 30),
                  TextButton(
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
                    child: Text(
                      appProvider.translate('ยกเลิก', 'Cancel'), 
                      style: TextStyle(color: isSuccess ? Colors.grey : Colors.red)
                    ),
                  ),
                  const SizedBox(height: 20),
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
          'title': 'เติมเงินสำเร็จ! 💰',
          'subtitle': 'ยอดเงิน ฿$_selectedAmount ถูกเพิ่มเข้ากระเป๋าของคุณแล้ว',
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle, color: Colors.green, size: 80),
            const SizedBox(height: 20),
            Text(appProvider.translate('เติมเงินสำเร็จ!', 'Top-up Successful!'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Text(
              appProvider.translate('ยอดเงิน ฿$_selectedAmount ถูกเพิ่มเข้ากระเป๋าแล้ว', '฿$_selectedAmount has been added to your wallet'),
              style: TextStyle(color: Theme.of(context).hintColor)
            ),
            const SizedBox(height: 25),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent.shade700,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () {
                  Navigator.pop(context); 
                  Navigator.pop(context); 
                },
                child: Text(appProvider.translate('กลับสู่หน้าหลัก', 'Back to Home'), style: const TextStyle(color: Colors.white, fontSize: 16)),
              ),
            )
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(icon: Icon(Icons.arrow_back_ios, color: Theme.of(context).iconTheme.color), onPressed: () => Navigator.pop(context)),
        title: Text(
          appProvider.translate('เติมเงิน', 'Top-up'), 
          style: TextStyle(color: Theme.of(context).textTheme.titleLarge?.color, fontWeight: FontWeight.bold)
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildCurrentBalance(appProvider),
              const SizedBox(height: 30),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 25),
                child: Text(
                  appProvider.translate('เลือกจำนวนเงิน', 'Select Amount'), 
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)
                ),
              ),
              const SizedBox(height: 15),
              _buildAmountGrid(),
              _buildCustomAmountField(appProvider),
              const SizedBox(height: 30),
              _buildConfirmButton(appProvider),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentBalance(AppProvider appProvider) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 25, vertical: 10),
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 15, offset: const Offset(0, 5))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.blue.withOpacity(0.1), borderRadius: BorderRadius.circular(15)),
                  child: Icon(Icons.account_balance_wallet, color: Colors.blueAccent.shade700, size: 28),
                ),
                const SizedBox(width: 15),
                Flexible(
                  child: Text(
                    appProvider.translate('ยอดเงินปัจจุบัน', 'Current Balance'), 
                    style: TextStyle(fontSize: 16, color: Theme.of(context).hintColor),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance.collection('USER').doc(currentUser?.uid).snapshots(),
            builder: (context, snapshot) {
              String balance = '0';
              if (snapshot.hasData && snapshot.data!.exists) {
                var data = snapshot.data!.data() as Map<String, dynamic>;
                balance = data['User_balance']?.toString() ?? '0';
              }
              return Text(
                '฿$balance', 
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAmountGrid() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 25),
      child: Wrap(
        spacing: 15,
        runSpacing: 15,
        children: _amountOptions.map((amount) {
          bool isSelected = _selectedAmount == amount;
          return GestureDetector(
            onTap: () {
              setState(() {
                _selectedAmount = amount;
                _amountController.text = amount.toString();
              });
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: (MediaQuery.of(context).size.width - 65) / 2, 
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: BoxDecoration(
                color: isSelected ? Colors.blueAccent.shade700 : Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: isSelected ? Colors.blueAccent.shade700 : Theme.of(context).dividerColor.withOpacity(0.1), width: 2),
                boxShadow: isSelected ? [BoxShadow(color: Colors.blueAccent.withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 4))] : [],
              ),
              child: Center(
                child: Text(
                  '฿$amount',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? Colors.white : Theme.of(context).textTheme.bodyLarge?.color,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCustomAmountField(AppProvider appProvider) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            appProvider.translate('ระบุจำนวนเงิน', 'Enter other amount'),
            style: TextStyle(fontSize: 14, color: Theme.of(context).hintColor, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _amountController,
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            decoration: InputDecoration(
              hintText: '0',
              prefixText: '฿ ',
              prefixStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.blueAccent),
              filled: true,
              fillColor: Theme.of(context).cardColor,
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide(color: Theme.of(context).dividerColor.withOpacity(0.1)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide(color: Theme.of(context).dividerColor.withOpacity(0.1)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: const BorderSide(color: Colors.blueAccent, width: 2),
              ),
            ),
            onChanged: (value) {
              setState(() {
                _selectedAmount = int.tryParse(value) ?? 0;
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildConfirmButton(AppProvider appProvider) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 25),
      child: SizedBox(
        width: double.infinity,
        height: 65,
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: _selectedAmount > 0 ? Colors.green : Colors.grey.shade300,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            elevation: _selectedAmount > 0 ? 5 : 0,
          ),
          onPressed: (_selectedAmount > 0 && !_isLoading) ? () => _processTopup(appProvider) : null,
          child: _isLoading 
            ? const CircularProgressIndicator(color: Colors.white)
            : Text(
                _selectedAmount > 0 
                  ? '${appProvider.translate('ยืนยันการเติมเงิน', 'Confirm Top-up')} ฿$_selectedAmount' 
                  : appProvider.translate('กรุณาเลือกจำนวนเงิน', 'Please select an amount'),
                style: TextStyle(color: _selectedAmount > 0 ? Colors.white : Colors.grey.shade600, fontSize: 18, fontWeight: FontWeight.bold),
              ),
        ),
      ),
    );
  }
}
