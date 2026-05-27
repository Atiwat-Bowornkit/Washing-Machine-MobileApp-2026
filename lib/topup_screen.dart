import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User; // 🌟 แก้ไข: ซ่อน User ของ Supabase เพื่อลดความสับสนกับ Firebase
import 'package:flutter_stripe/flutter_stripe.dart';
import 'app_provider.dart';

class TopupScreen extends StatefulWidget {
  const TopupScreen({super.key});

  @override
  State<TopupScreen> createState() => _TopupScreenState();
}

class _TopupScreenState extends State<TopupScreen> {
  final User? currentUser = FirebaseAuth.instance.currentUser;
  int _selectedAmount = 0; 
  bool _isLoading = false;

  final List<int> _amountOptions = [50, 100, 200, 500, 1000];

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
      // 🌟 1. เรียก Edge Function เพื่อสร้าง PaymentIntent
      final response = await Supabase.instance.client.functions.invoke(
        'payment-sheet',
        body: {'amount': _selectedAmount},
      );

      if (response.data == null || response.data['clientSecret'] == null) {
        throw Exception('Failed to create payment intent');
      }

      final String clientSecret = response.data['clientSecret'];

      // 🌟 2. เตรียม Stripe Payment Sheet
      await Stripe.instance.initPaymentSheet(
        paymentSheetParameters: SetupPaymentSheetParameters(
          paymentIntentClientSecret: clientSecret,
          merchantDisplayName: 'SakPhaJaw App',
          allowsDelayedPaymentMethods: true, 
          style: Theme.of(context).brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
          appearance: PaymentSheetAppearance(
            colors: PaymentSheetAppearanceColors(
              primary: Colors.blueAccent.shade700,
            ),
            shapes: const PaymentSheetShape(
              borderRadius: 12,
              borderWidth: 0.5,
            ),
          ),
          billingDetails: BillingDetails(
            email: currentUser?.email, // ส่งอีเมลผู้ใช้ไปด้วยเพื่อช่วยให้ Stripe อนุมัติง่ายขึ้น
          ),
        ),
      );

      // 🌟 3. แสดง Payment Sheet
      await Stripe.instance.presentPaymentSheet();

      // 🌟 4. อัปเดตข้อมูลลง Firestore หลังจากจ่ายเงินสำเร็จ
      await _updateUserBalance(appProvider);

    } catch (e) {
      setState(() => _isLoading = false);
      
      if (e is StripeException) {
        // ถ้าผู้ใช้ยกเลิกการจ่ายเงิน ไม่ต้องโชว์ Error ใหญ่
        if (e.error.code == FailureCode.Canceled) return;
        
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Payment Error: ${e.error.localizedMessage}'), 
          backgroundColor: Colors.red
        ));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(appProvider.translate('เกิดข้อผิดพลาด: $e', 'An error occurred: $e')), 
          backgroundColor: Colors.red
        ));
      }
    }
  }

  Future<void> _updateUserBalance(AppProvider appProvider) async {
    try {
      DocumentReference userRef = FirebaseFirestore.instance.collection('USER').doc(currentUser!.uid);
      DocumentReference historyRef = FirebaseFirestore.instance.collection('TOPUP_HISTORY').doc();

      await FirebaseFirestore.instance.runTransaction((transaction) async {
        DocumentSnapshot userSnap = await transaction.get(userRef);
        
        if (!userSnap.exists) {
          throw Exception(appProvider.translate("ไม่พบข้อมูลผู้ใช้", "User data not found"));
        }

        var balanceData = (userSnap.data() as Map<String, dynamic>)['User_balance'] ?? 0;
        int currentBalance = (balanceData is num) ? balanceData.toInt() : (int.tryParse(balanceData.toString()) ?? 0);

        int newBalance = currentBalance + _selectedAmount;
        transaction.update(userRef, {'User_balance': newBalance});

        transaction.set(historyRef, {
          'User_ID': currentUser!.uid,
          'Topup_amount': _selectedAmount,
          'Topup_timestamp': Timestamp.now(),
          'Topup_status': 'success', 
          'Topup_method': 'Stripe',
        });

        DocumentReference notifyRef = FirebaseFirestore.instance
            .collection('USER')
            .doc(currentUser!.uid)
            .collection('NOTIFICATION')
            .doc();
        transaction.set(notifyRef, {
          'title': appProvider.translate('เติมเงินสำเร็จ', 'Top-up Successful'),
          'subtitle': appProvider.translate('ยอดเงิน ฿$_selectedAmount ถูกเพิ่มเข้าวอลเล็ตของคุณแล้ว', 'Amount ฿$_selectedAmount has been added to your wallet'),
          'timestamp': Timestamp.now(),
          'type': 'topup',
          'is_unread': true,
        });
      });

      if (mounted) {
        setState(() => _isLoading = false);
        _showSuccessDialog(appProvider);
      }
    } catch (e) {
      throw Exception('Firestore Update Error: $e');
    }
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
            ),            const SizedBox(height: 25),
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
            const Spacer(),
            _buildConfirmButton(appProvider),
            const SizedBox(height: 40),
          ],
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
            onTap: () => setState(() => _selectedAmount = amount),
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
