import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'constants.dart';
import 'app_provider.dart';
import 'animations.dart';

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

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(appProvider.translate('แจ้งปัญหา', 'Report an Issue')),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.translucent,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              _buildWasherSelector(appProvider).animate().fadeIn(duration: 300.ms),

              _buildSectionTitle(appProvider.translate('ปัญหาที่พบ', 'What went wrong?')),
              _buildQuickIssues(appProvider).animate().fadeIn(duration: 300.ms, delay: 60.ms),
              const SizedBox(height: 12),
              _buildTextField(
                controller: _titleController,
                hint: appProvider.translate('หัวข้อปัญหา', 'Issue title'),
                validator: (value) => value == null || value.trim().isEmpty
                  ? appProvider.translate('กรุณาระบุหัวข้อปัญหา', 'Please enter issue title')
                  : null,
                onChanged: (_) => setState(() {}),
              ).animate().fadeIn(duration: 300.ms, delay: 100.ms),

              _buildSectionTitle(appProvider.translate('รายละเอียด', 'Details')),
              _buildTextField(
                controller: _detailController,
                hint: appProvider.translate(
                  'อธิบายสิ่งที่เกิดขึ้น เช่น เวลาที่พบ อาการของเครื่อง',
                  'Describe what happened, e.g. when it occurred and what the machine did',
                ),
                maxLines: 5,
                maxLength: 500,
                validator: (value) => value == null || value.trim().isEmpty
                  ? appProvider.translate('กรุณาระบุรายละเอียด', 'Please enter details')
                  : null,
              ).animate().fadeIn(duration: 300.ms, delay: 140.ms),

              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 16, color: Theme.of(context).hintColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      appProvider.translate(
                        'ทีมงานจะตรวจสอบและแจ้งผลให้ทราบผ่านการแจ้งเตือน',
                        'Our team will review it and update you via notifications.',
                      ),
                      style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor, height: 1.4),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _buildSubmitButton(appProvider),
    );
  }

  Widget _buildSubmitButton(AppProvider appProvider) {
    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(top: BorderSide(color: AppConstants.borderOf(context))),
      ),
      child: PressableScale(
        enabled: !_isLoading,
        pressedScale: 0.97,
        child: SizedBox(
          height: 52,
          child: ElevatedButton(
            onPressed: _isLoading ? null : () => _submitReport(appProvider),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: _isLoading
                  ? const SizedBox(
                      key: ValueKey('loading'),
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : Text(appProvider.translate('ส่งรายงาน', 'Submit Report'), key: const ValueKey('label')),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickIssues(AppProvider appProvider) {
    final issues = [
      appProvider.translate('เครื่องไม่ทำงาน', 'Machine won\'t start'),
      appProvider.translate('ตัดเงินแต่เครื่องไม่ทำงาน', 'Charged but not started'),
      appProvider.translate('เครื่องไม่ปั่น', 'Not spinning'),
      appProvider.translate('น้ำไม่เข้า / ไม่ระบาย', 'Water not filling / draining'),
      appProvider.translate('ประตูเปิดไม่ได้', 'Door won\'t open'),
      appProvider.translate('มีเสียงดังผิดปกติ', 'Unusual noise'),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: issues.map((issue) {
        final selected = _titleController.text == issue;
        return PressableScale(
          pressedScale: 0.94,
          child: GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _titleController.text = selected ? '' : issue);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: selected ? AppConstants.primaryColor.withOpacity(0.08) : Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selected ? AppConstants.primaryColor : AppConstants.borderOf(context),
                  width: selected ? 1.5 : 1,
                ),
              ),
              child: Text(
                issue,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? AppConstants.primaryColor : Theme.of(context).textTheme.bodyLarge?.color,
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildWasherSelector(AppProvider appProvider) {
    if (widget.washerId != 'DORMITORY') {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(AppConstants.cardRadius),
          border: Border.all(color: AppConstants.borderOf(context)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppConstants.primaryColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.local_laundry_service_outlined, color: AppConstants.primaryColor, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.washerName,
                    style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    'ID ${widget.washerId}',
                    style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
          child: Text(
            appProvider.translate('เครื่องที่พบปัญหา', 'Machine'),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
        StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection(AppConstants.colWasher)
              .where('Dormitory_ID', isEqualTo: widget.dormitoryId)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const SizedBox(height: 52, child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
            }

            var washers = snapshot.data?.docs ?? [];

            return DropdownButtonFormField<String>(
              value: _selectedWasherId == 'DORMITORY' ? null : _selectedWasherId,
              hint: Text(appProvider.translate('เลือกเครื่องซักผ้า', 'Select a machine')),
              isExpanded: true,
              icon: Icon(Icons.keyboard_arrow_down_rounded, color: Theme.of(context).hintColor),
              borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.local_laundry_service_outlined, size: 20),
              ),
              items: washers.map((doc) {
                var data = doc.data() as Map<String, dynamic>;
                String name = data['Washer_name'] ?? 'Machine';
                String location = data['Washer_location'] ?? '';
                return DropdownMenuItem<String>(
                  value: doc.id,
                  child: Text(location.isNotEmpty ? '$name · $location' : name, overflow: TextOverflow.ellipsis),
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
            );
          },
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
      child: Text(
        title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    int maxLines = 1,
    int? maxLength,
    String? Function(String?)? validator,
    ValueChanged<String>? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      maxLength: maxLength,
      validator: validator,
      onChanged: onChanged,
      textInputAction: maxLines > 1 ? TextInputAction.newline : TextInputAction.next,
      style: const TextStyle(fontSize: 15),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: Theme.of(context).hintColor.withOpacity(0.7), fontSize: 14.5),
        counterStyle: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
      ),
    );
  }
}
