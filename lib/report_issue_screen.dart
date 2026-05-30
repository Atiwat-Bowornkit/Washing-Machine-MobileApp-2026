import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'constants.dart';
import 'app_provider.dart';

class ReportIssueScreen extends StatefulWidget {
  final String washerId;
  final String washerName;
  final String dormitoryId;

  const ReportIssueScreen({
    super.key,
    required this.washerId,
    required this.washerName,
    required this.dormitoryId,
  });

  @override
  State<ReportIssueScreen> createState() => _ReportIssueScreenState();
}

class _ReportIssueScreenState extends State<ReportIssueScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _detailController = TextEditingController();
  bool _isLoading = false;

  String? _selectedWasherId;
  String? _selectedWasherName;

  @override
  void initState() {
    super.initState();
    _selectedWasherId = widget.washerId;
    _selectedWasherName = widget.washerName;
  }

  Future<void> _submitReport(AppProvider appProvider) async {
    if (!_formKey.currentState!.validate()) return;
    
    if (_selectedWasherId == null || _selectedWasherId == 'DORMITORY') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(appProvider.translate('กรุณาเลือกเครื่องซักผ้า', 'Please select a washing machine')),
          backgroundColor: AppConstants.warningColor,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    final user = FirebaseAuth.instance.currentUser;

    try {
      await FirebaseFirestore.instance.collection(AppConstants.colReport).add({
        'Dormitory_ID': widget.dormitoryId,
        'Washer_ID': _selectedWasherId,
        'Washer_Name': _selectedWasherName,
        'User_ID': user?.uid ?? 'anonymous',
        'Report_name': _titleController.text.trim(),
        'Report_detail': _detailController.text.trim(),
        'Report_status': 'pending',
        'Report_timestamp': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(appProvider.translate('ส่งรายงานปัญหาเรียบร้อยแล้ว ขอบคุณที่แจ้งให้ทราบครับ', 'Report submitted successfully. Thank you for letting us know.')),
            backgroundColor: AppConstants.successColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${appProvider.translate('เกิดข้อผิดพลาด', 'Error')}: $e'),
            backgroundColor: AppConstants.errorColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          appProvider.translate('แจ้งปัญหาเครื่องซักผ้า', 'Report Washer Issue'),
          style: TextStyle(
            color: Theme.of(context).textTheme.bodyLarge?.color,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.5,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: Theme.of(context).iconTheme.color, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Machine Selection / Info
              _buildWasherSelector(appProvider, isDark),
              const SizedBox(height: 30),
              
              // Title Field
              _buildSectionTitle(appProvider.translate('หัวข้อปัญหา', 'Issue Title')),
              const SizedBox(height: 10),
              _buildTextField(
                controller: _titleController,
                hint: appProvider.translate('เช่น เครื่องไม่ปั่น, เหรียญติด', 'e.g. Machine not spinning, Coin stuck'),
                icon: Icons.title_rounded,
                validator: (value) => value == null || value.isEmpty 
                  ? appProvider.translate('กรุณาระบุหัวข้อปัญหา', 'Please enter issue title') 
                  : null,
              ),
              const SizedBox(height: 25),

              // Detail Field
              _buildSectionTitle(appProvider.translate('รายละเอียดเพิ่มเติม', 'More Details')),
              const SizedBox(height: 10),
              _buildTextField(
                controller: _detailController,
                hint: appProvider.translate('กรุณาอธิบายรายละเอียดปัญหาที่พบ...', 'Please describe the problem you encountered...'),
                icon: Icons.description_rounded,
                maxLines: 5,
                validator: (value) => value == null || value.isEmpty 
                  ? appProvider.translate('กรุณาระบุรายละเอียด', 'Please enter details') 
                  : null,
              ),
              const SizedBox(height: 40),

              // Submit Button
              SizedBox(
                width: double.infinity,
                height: 60,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : () => _submitReport(appProvider),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppConstants.errorColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    elevation: 0,
                  ),
                  child: _isLoading
                      ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3))
                      : Text(
                          appProvider.translate('ส่งรายงาน', 'Submit Report'),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWasherSelector(AppProvider appProvider, bool isDark) {
    if (widget.washerId != 'DORMITORY') {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(isDark ? 0.2 : 0.04),
              blurRadius: 15,
              offset: const Offset(0, 8),
            )
          ],
          border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.05)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppConstants.errorColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.report_problem_rounded, color: AppConstants.errorColor, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.washerName,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: -0.5),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'ID: ${widget.washerId}',
                    style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle(appProvider.translate('เลือกเครื่องซักผ้าที่พบปัญหา', 'Select Washing Machine')),
        const SizedBox(height: 10),
        StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection(AppConstants.colWasher)
              .where('Dormitory_ID', isEqualTo: widget.dormitoryId)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Container(
                height: 60,
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
              );
            }
            
            var washers = snapshot.data?.docs ?? [];
            
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.1)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedWasherId == 'DORMITORY' ? null : _selectedWasherId,
                  hint: Text(appProvider.translate('กรุณาเลือกเครื่องซักผ้า...', 'Select machine...')),
                  isExpanded: true,
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, color: AppConstants.primaryColor),
                  borderRadius: BorderRadius.circular(20),
                  items: washers.map((doc) {
                    var data = doc.data() as Map<String, dynamic>;
                    String name = data['Washer_name'] ?? 'Machine';
                    String location = data['Washer_location'] ?? '';
                    return DropdownMenuItem<String>(
                      value: doc.id,
                      child: Text('$name ($location)'),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      var doc = washers.firstWhere((d) => d.id == val);
                      var data = doc.data() as Map<String, dynamic>;
                      setState(() {
                        _selectedWasherId = val;
                        _selectedWasherName = data['Washer_name'] ?? 'Machine';
                      });
                    }
                  },
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: -0.3),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      validator: validator,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: Theme.of(context).hintColor.withOpacity(0.5), fontSize: 15),
        prefixIcon: Padding(
          padding: EdgeInsets.only(bottom: maxLines > 1 ? (maxLines * 15.0) : 0),
          child: Icon(icon, color: AppConstants.primaryColor.withOpacity(0.7), size: 22),
        ),
        filled: true,
        fillColor: Theme.of(context).cardColor,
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
          borderSide: const BorderSide(color: AppConstants.primaryColor, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      ),
    );
  }
}
