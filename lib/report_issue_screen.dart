import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase, FileOptions;
import 'app_buttons.dart';
import 'app_tokens.dart';
import 'constants.dart';
import 'hero_kit.dart';
import 'sak_art.dart';
import 'app_provider.dart';
import 'animations.dart';

/// 27 · แจ้งปัญหา
///
/// - washerId = เครื่องที่เปิดมาจากหน้าเครื่อง (ล็อกไว้) · 'DORMITORY' = ให้ผู้ใช้เลือกเครื่องในหอ
/// - dormitoryId ว่าง (เปิดจากหน้าแรก / ศูนย์ช่วยเหลือ) = เลือกได้ทุกเครื่องในระบบ แล้วใช้หอของเครื่องนั้น
/// - แนบรูปไม่บังคับ → Supabase Storage bucket `reports` แล้วเขียน REPORT.Report_image (URL)
class ReportIssueScreen extends StatefulWidget {
  final String washerId;
  final String washerName;
  final String dormitoryId;

  const ReportIssueScreen({
    super.key,
    this.washerId = 'DORMITORY',
    this.washerName = '',
    this.dormitoryId = '',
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
  String? _selectedDormId;
  String _selectedLabel = '';
  File? _image;

  bool get _locked => widget.washerId != 'DORMITORY';

  @override
  void initState() {
    super.initState();
    _selectedWasherId = widget.washerId;
    _selectedDormId = widget.dormitoryId.isEmpty ? null : widget.dormitoryId;
    _selectedLabel = widget.washerName;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _detailController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final XFile? x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, maxHeight: 1280, imageQuality: 75);
      if (x != null && mounted) setState(() => _image = File(x.path));
    } catch (e) {
      debugPrint('Error picking image: $e');
    }
  }

  /// อัปโหลดรูปไป Supabase (bucket `reports`) — ล้มเหลว = คืน null (ยังส่งรายงานได้)
  Future<String?> _uploadImage(String uid) async {
    final file = _image;
    if (file == null) return null;
    try {
      final supabase = Supabase.instance.client;
      final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await supabase.storage.from('reports').upload(path, file, fileOptions: const FileOptions(upsert: false));
      return supabase.storage.from('reports').getPublicUrl(path);
    } catch (e) {
      debugPrint('Report image upload error: $e');
      return null;
    }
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
      final imageUrl = user == null ? null : await _uploadImage(user.uid);
      await FirebaseFirestore.instance.collection(AppConstants.colReport).add({
        'Dormitory_ID': _selectedDormId ?? widget.dormitoryId,
        'Washer_ID': _selectedWasherId,
        'User_ID': user?.uid ?? 'anonymous',
        'Report_name': _titleController.text.trim(),
        'Report_detail': _detailController.text.trim(),
        'Report_status': 'pending',
        if (imageUrl != null) 'Report_image': imageUrl,
        'created_at': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        final imageFailed = _image != null && imageUrl == null;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(imageFailed
                ? appProvider.translate('ส่งรายงานแล้ว แต่แนบรูปไม่สำเร็จ', 'Report sent, but the photo could not be attached')
                : appProvider.translate('ส่งรายงานปัญหาเรียบร้อยแล้ว ขอบคุณครับ', 'Report submitted. Thank you!')),
            backgroundColor: imageFailed ? AppConstants.warningColor : AppConstants.successColor,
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
    final t = Provider.of<AppProvider>(context);
    final tk = context.sak;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      behavior: HitTestBehavior.translucent,
      child: HeroPage(
        heroHeight: 196,
        overlap: 36,
        hero: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HeroTopBar(leading: HeroIconButton.back(context), title: t.translate('แจ้งปัญหา', 'Report a problem')),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.translate('เกิดอะไรขึ้น?', 'What happened?'),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white)),
                  Text(t.translate('ทีมงานจะตรวจสอบและแจ้งกลับภายใน 24 ชม.', 'Our team will review and reply within 24 hours'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted)),
                ],
              ),
            ),
          ],
        ),
        bottom: BottomCta(children: [
          PrimaryButton(
            label: t.translate('ส่งรายงาน', 'Submit report'),
            icon: Icons.send_rounded,
            busy: _isLoading,
            onPressed: _isLoading ? null : () => _submitReport(t),
          ),
        ]),
        children: [
          OverlapCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FieldLabel(t.translate('เครื่องที่พบปัญหา', 'Machine with the problem')),
                _buildWasherButton(t),
              ],
            ),
          ).animate().fadeIn(duration: 300.ms),
          const SizedBox(height: 14),
          SoftCard(
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FieldLabel(t.translate('ปัญหาที่พบ', 'What went wrong?')),
                  const SizedBox(height: 4),
                  _buildQuickIssues(t),
                  // หัวข้อปัญหา (ชิปเติมให้ — แก้เองได้)
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _titleController,
                    style: TextStyle(color: tk.ink),
                    onChanged: (_) => setState(() {}),
                    validator: (value) =>
                        value == null || value.trim().isEmpty ? t.translate('กรุณาเลือกหรือระบุปัญหา', 'Please pick or type the problem') : null,
                    decoration: InputDecoration(
                      hintText: t.translate('หรือพิมพ์หัวข้อปัญหาเอง', 'Or type the problem'),
                      hintStyle: TextStyle(color: tk.text3),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FieldLabel(t.translate('รายละเอียด', 'Details')),
                  TextFormField(
                    controller: _detailController,
                    maxLines: 4,
                    maxLength: 500,
                    style: TextStyle(color: tk.ink, fontSize: 15),
                    textInputAction: TextInputAction.newline,
                    validator: (value) =>
                        value == null || value.trim().isEmpty ? t.translate('กรุณาระบุรายละเอียด', 'Please enter details') : null,
                    decoration: InputDecoration(
                      hintText: t.translate('อธิบายสิ่งที่เกิดขึ้น เช่น เวลาที่พบ อาการของเครื่อง', 'Describe what happened, e.g. when and what the machine did'),
                      hintStyle: TextStyle(color: tk.text3, fontSize: 14.5),
                      counterStyle: TextStyle(fontFamily: AppConstants.fontFamily, color: tk.text3, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 4),
                  _buildImagePicker(t),
                ],
              ),
            ),
          ).animate().fadeIn(duration: 300.ms, delay: 60.ms),
        ],
      ),
    );
  }

  Widget _buildImagePicker(AppProvider t) {
    final tk = context.sak;
    final img = _image;
    return Row(
      children: [
        Semantics(
          button: true,
          label: t.translate('แนบรูปประกอบ', 'Attach a photo'),
          child: GestureDetector(
            onTap: _pickImage,
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: tk.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: tk.ring),
                image: img == null ? null : DecorationImage(image: FileImage(img), fit: BoxFit.cover),
              ),
              child: img == null ? Icon(Icons.add_photo_alternate_outlined, color: tk.text2, size: 26) : null,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            img == null ? t.translate('แนบรูปประกอบ (ไม่บังคับ)', 'Attach a photo (optional)') : t.translate('แนบรูปแล้ว · แตะเพื่อเปลี่ยน', 'Photo attached · tap to change'),
            style: TextStyle(fontSize: 13, color: tk.text2),
          ),
        ),
        if (img != null)
          IconButton(
            tooltip: t.translate('ลบรูป', 'Remove photo'),
            icon: Icon(Icons.close_rounded, color: tk.text2),
            onPressed: () => setState(() => _image = null),
          ),
      ],
    );
  }

  Widget _buildQuickIssues(AppProvider appProvider) {
    final tk = context.sak;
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
        return Semantics(
          selected: selected,
          button: true,
          child: PressableScale(
            pressedScale: 0.94,
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _titleController.text = selected ? '' : issue);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: selected ? tk.soft : tk.surface,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: selected ? tk.primaryText : tk.ring, width: selected ? 2 : 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selected) ...[Icon(Icons.check_rounded, size: 16, color: tk.primaryText), const SizedBox(width: 4)],
                    Text(issue,
                        style: TextStyle(fontSize: 13.5, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? tk.primaryText : tk.ink)),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  /// ปุ่มเลือกเครื่อง (ภาพเครื่อง + ชื่อ + ลูกศรลง) — เครื่องที่ล็อกไว้กดไม่ได้
  Widget _buildWasherButton(AppProvider t) {
    final tk = context.sak;
    final label = _selectedLabel.isNotEmpty ? _selectedLabel : t.translate('เลือกเครื่องซักผ้า', 'Select a machine');
    return Material(
      color: tk.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button), side: BorderSide(color: tk.ring)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _locked ? null : () => _openPicker(t),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              SakArt.washer(size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: _selectedLabel.isNotEmpty ? tk.ink : tk.text3)),
              ),
              if (!_locked) Icon(Icons.keyboard_arrow_down_rounded, color: tk.text2),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openPicker(AppProvider t) async {
    final db = FirebaseFirestore.instance;
    Query<Map<String, dynamic>> q = db.collection(AppConstants.colWasher);
    if (widget.dormitoryId.isNotEmpty) q = q.where('Dormitory_ID', isEqualTo: widget.dormitoryId);
    List<QueryDocumentSnapshot<Map<String, dynamic>>> washers;
    Map<String, String> dormNames = {};
    try {
      washers = (await q.get()).docs.toList();
      if (widget.dormitoryId.isEmpty) {
        final dorms = await db.collection(AppConstants.colDormitory).get();
        dormNames = {for (final d in dorms.docs) d.id: (d.data()['Dormitory_name'] as String?) ?? ''};
      }
    } catch (e) {
      debugPrint('Load washers error: $e');
      return;
    }
    if (!mounted) return;
    String labelOf(Map<String, dynamic> w) {
      final name = (w['Washer_name'] as String?) ?? 'Machine';
      final dorm = dormNames[(w['Dormitory_ID'] as String?) ?? ''] ?? '';
      final loc = (w['Washer_location'] as String?) ?? '';
      if (dorm.isNotEmpty) return '$dorm · $name';
      return loc.isNotEmpty ? '$name · $loc' : name;
    }

    washers.sort((a, b) => labelOf(a.data()).compareTo(labelOf(b.data())));
    final picked = await showModalBottomSheet<QueryDocumentSnapshot<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final tk = ctx.sak;
        return Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
          padding: EdgeInsets.fromLTRB(12, 10, 12, 12 + MediaQuery.paddingOf(ctx).bottom),
          decoration: BoxDecoration(color: tk.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: tk.ring, borderRadius: BorderRadius.circular(2))),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(t.translate('เลือกเครื่องซักผ้า', 'Select a machine'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: tk.ink)),
              ),
              if (washers.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(t.translate('ยังไม่มีเครื่องซักผ้า', 'No machines yet'), style: TextStyle(color: tk.text2)),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final w in washers)
                        ListTile(
                          minTileHeight: 56,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          leading: SakArt.washer(size: 26),
                          title: Text(labelOf(w.data()), style: TextStyle(color: tk.ink, fontWeight: FontWeight.w600)),
                          trailing: w.id == _selectedWasherId ? Icon(Icons.check_rounded, color: tk.primaryText) : null,
                          onTap: () => Navigator.pop(ctx, w),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedWasherId = picked.id;
      _selectedDormId = (picked.data()['Dormitory_ID'] as String?) ?? _selectedDormId;
      _selectedLabel = labelOf(picked.data());
    });
  }
}
