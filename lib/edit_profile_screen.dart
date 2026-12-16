import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase, FileOptions; // 🌟 ใช้ Supabase
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'app_buttons.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'constants.dart';
import 'birthdate_field.dart';
import 'hero_kit.dart';

class EditProfileScreen extends StatefulWidget {
  final String currentName;
  final String currentPhone;
  final String? currentImageUrl;
  final DateTime? currentBirthdate;

  const EditProfileScreen({
    super.key,
    this.currentBirthdate,
    required this.currentName,
    required this.currentPhone,
    this.currentImageUrl,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  
  File? _pickedImage;
  String? _currentImageUrl;
  DateTime? _birthdate;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.currentName);
    
    // ตรวจสอบว่าถ้าเบอร์ที่ส่งมาไม่ใช่ตัวเลข (เช่น "ไม่ระบุเบอร์โทรศัพท์") ให้แสดงเป็นช่องว่าง
    bool isNotSpecified = !RegExp(r'^[0-9]+$').hasMatch(widget.currentPhone);
    _phoneController = TextEditingController(text: isNotSpecified ? '' : widget.currentPhone);
    
    _currentImageUrl = widget.currentImageUrl;
    _birthdate = widget.currentBirthdate;

    _nameController.selection = TextSelection.fromPosition(TextPosition(offset: _nameController.text.length));
    _phoneController.selection = TextSelection.fromPosition(TextPosition(offset: _phoneController.text.length));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    try {
      final XFile? image = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 75,
      );
      if (image != null) {
        setState(() => _pickedImage = File(image.path));
      }
    } catch (e) {
      debugPrint('Error picking image: $e');
    }
  }

  Future<void> _updateProfile() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      String? imageUrl = _currentImageUrl;

      // 🌟 1. อัปโหลดรูปไปที่ Supabase
      if (_pickedImage != null) {
        final supabase = Supabase.instance.client;
        final fileName = '${user.uid}.jpg';
        final filePath = 'profile_pics/$fileName';

        try {
          // อัปโหลดไฟล์ (upsert: true จะทับไฟล์เดิมที่มีชื่อเดียวกัน)
          debugPrint('Uploading to Supabase: $filePath');
          await supabase.storage.from('profiles').upload(
            filePath,
            _pickedImage!,
            fileOptions: const FileOptions(upsert: true),
          );
          
          // ดึง Public URL
          final String publicUrl = supabase.storage.from('profiles').getPublicUrl(filePath);
          imageUrl = publicUrl;
          
          // เพิ่ม Timestamp ต่อท้ายเพื่อกัน Cache (ให้รูปเปลี่ยนทันทีเมื่ออัปโหลดใหม่)
          imageUrl = '$imageUrl?t=${DateTime.now().millisecondsSinceEpoch}';
          debugPrint('Upload success. Public URL: $imageUrl');
          
        } catch (storageError) {
          debugPrint('Supabase Storage Detailed Error: $storageError');
          if (storageError.toString().contains('403')) {
            throw Exception('Permission Denied (403): กรุณาตรวจสอบว่าตั้งค่า RLS Policy ใน Supabase ให้ Allow Insert/Update แล้ว');
          } else if (storageError.toString().contains('401')) {
            throw Exception('Unauthorized (401): กรุณาตรวจสอบว่า API Key (anonKey) ใน main.dart ถูกต้อง');
          } else {
            throw Exception('Supabase Storage Error: $storageError');
          }
        }
      }

      // 2. อัปเดตข้อมูลลง Firestore (ยังใช้ Firestore เก็บ Metadata เหมือนเดิม)
      await FirebaseFirestore.instance
          .collection(AppConstants.colUser)
          .doc(user.uid)
          .update({
        'User_name': _nameController.text.trim(),
        'User_phone': _phoneController.text.trim(),
        'User_image_url': imageUrl,
        'User_birthdate': Timestamp.fromDate(_birthdate!), // validator การันตีว่าไม่ว่าง
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(Provider.of<AppProvider>(context, listen: false).translate('อัปเดตข้อมูลสำเร็จ', 'Profile updated')), backgroundColor: AppConstants.successColor),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${Provider.of<AppProvider>(context, listen: false).translate('เกิดข้อผิดพลาด', 'Error')}: $e'), backgroundColor: AppConstants.errorColor),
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
    final email = FirebaseAuth.instance.currentUser?.email ?? '';
    final name = _nameController.text.trim();
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    final ImageProvider? image =
        _pickedImage != null ? FileImage(_pickedImage!) : (_currentImageUrl != null ? CachedNetworkImageProvider(_currentImageUrl!) : null);

    return HeroPage(
      heroHeight: 262,
      overlap: 40,
      hero: Column(
        children: [
          HeroTopBar(leading: HeroIconButton.back(context), title: t.translate('แก้ไขข้อมูลส่วนตัว', 'Edit profile')),
          const SizedBox(height: 8),
          Semantics(
            button: true,
            label: t.translate('เปลี่ยนรูปโปรไฟล์', 'Change profile photo'),
            child: GestureDetector(
              onTap: _pickImage,
              child: SizedBox(
                width: 104,
                height: 104,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 104,
                      height: 104,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.22)),
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.warm,
                          image: image == null ? null : DecorationImage(image: image, fit: BoxFit.cover),
                        ),
                        alignment: Alignment.center,
                        child: image == null
                            ? Text(initial, style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w700, color: AppColors.onWarm))
                            : null,
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 2,
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: AppColors.primary, width: 2)),
                        child: const Icon(Icons.photo_camera_outlined, size: 18, color: AppColors.primary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(t.translate('แตะเพื่อเปลี่ยนรูป', 'Tap to change photo'),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted)),
        ],
      ),
      bottom: BottomCta(children: [
        PrimaryButton(label: t.translate('บันทึกข้อมูล', 'Save'), busy: _isLoading, onPressed: _isLoading ? null : _updateProfile),
      ]),
      children: [
        OverlapCard(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FieldLabel(t.translate('ชื่อที่แสดง', 'Display name')),
                _buildTextField(
                  controller: _nameController,
                  hintText: t.translate('ชื่อ-นามสกุล หรือชื่อเล่น', 'Your name'),
                  icon: Icons.person_outline_rounded,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return t.translate('กรุณากรอกชื่อ', 'Enter your name');
                    if (value.trim().length < 3) return t.translate('ชื่อต้องมีความยาวอย่างน้อย 3 ตัวอักษร', 'At least 3 characters');
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                FieldLabel(t.translate('อีเมล', 'Email')),
                TextFormField(
                  initialValue: email,
                  readOnly: true,
                  enabled: false,
                  style: TextStyle(color: tk.text2),
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.mail_outline_rounded, size: 20, color: tk.text2),
                    suffixIcon: Icon(Icons.lock_outline_rounded, size: 18, color: tk.text3),
                    filled: true,
                    fillColor: tk.isDark ? tk.soft : AppColors.neutralSoft,
                    disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.button), borderSide: BorderSide(color: tk.divider)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 2),
                  child: Text(t.translate('เปลี่ยนอีเมลได้ที่ศูนย์ช่วยเหลือ', 'Change your email via the Help Center'),
                      style: TextStyle(fontSize: 12, color: tk.text2)),
                ),
                const SizedBox(height: 14),
                FieldLabel(t.translate('เบอร์โทรศัพท์', 'Phone number')),
                _buildTextField(
                  controller: _phoneController,
                  hintText: t.translate('เช่น 0812345678', 'e.g. 0812345678'),
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return t.translate('กรุณากรอกเบอร์โทรศัพท์', 'Enter your phone number');
                    if (!RegExp(r'^[0-9]{10}$').hasMatch(value.trim())) {
                      return t.translate('กรุณากรอกเบอร์โทรศัพท์ให้ครบ 10 หลัก', 'Phone number must be 10 digits');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                FieldLabel(t.translate('วันเกิด', 'Birthdate')),
                BirthdateField(
                  value: _birthdate,
                  label: t.translate('วันเกิด', 'Birthdate'),
                  hint: t.translate('เลือกวันเกิด', 'Select your birthdate'),
                  required: true,
                  requiredMessage: t.translate('กรุณาเลือกวันเกิด', 'Select your birthdate'),
                  onChanged: (d) => setState(() => _birthdate = d),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required IconData icon,
    String? hintText,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    final tk = context.sak;
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,
      style: TextStyle(color: tk.ink),
      autovalidateMode: AutovalidateMode.onUnfocus,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: TextStyle(fontFamily: AppConstants.fontFamily, color: tk.text3),
        prefixIcon: Icon(icon, size: 20, color: tk.text2),
      ),
    );
  }
}
