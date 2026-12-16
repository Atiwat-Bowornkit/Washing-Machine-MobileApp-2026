import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // 🌟 ใช้ Supabase
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'constants.dart';
import 'birthdate_field.dart';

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
          const SnackBar(content: Text('อัปเดตข้อมูลสำเร็จ'), backgroundColor: Colors.green),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('เกิดข้อผิดพลาด: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          'แก้ไขข้อมูลส่วนตัว', 
          style: TextStyle(
            color: Theme.of(context).textTheme.titleLarge?.color, 
            fontWeight: FontWeight.bold
          )
        ),
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, color: Theme.of(context).iconTheme.color),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(25),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Center(
                child: Stack(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppConstants.primaryTextOf(context), width: 3),
                      ),
                      child: CircleAvatar(
                        radius: 60,
                        backgroundColor: Theme.of(context).dividerColor.withValues(alpha: 0.1),
                        backgroundImage: _pickedImage != null
                            ? FileImage(_pickedImage!)
                            : (_currentImageUrl != null
                                ? CachedNetworkImageProvider(_currentImageUrl!)
                                : null) as ImageProvider?,
                        child: (_pickedImage == null && _currentImageUrl == null)
                            ? Icon(Icons.person, size: 60, color: Theme.of(context).dividerColor)
                            : null,
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: GestureDetector(
                        onTap: _pickImage,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppConstants.primaryOf(context),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.camera_alt, color: Colors.white, size: 20),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 40),
              _buildTextField(
                controller: _nameController,
                label: 'ชื่อ-นามสกุล',
                icon: Icons.person_outline,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return 'กรุณากรอกชื่อ';
                  if (value.trim().length < 3) return 'ชื่อต้องมีความยาวอย่างน้อย 3 ตัวอักษร';
                  return null;
                },
              ),
              const SizedBox(height: 20),
              _buildTextField(
                controller: _phoneController,
                label: 'เบอร์โทรศัพท์',
                hintText: 'เช่น 0812345678',
                icon: Icons.phone_android_outlined,
                keyboardType: TextInputType.phone,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return 'กรุณากรอกเบอร์โทรศัพท์';
                  if (!RegExp(r'^[0-9]{10}$').hasMatch(value.trim())) {
                    return 'กรุณากรอกเบอร์โทรศัพท์ให้ครบ 10 หลัก';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),
              BirthdateField(
                value: _birthdate,
                label: 'วันเกิด',
                required: true,
                requiredMessage: 'กรุณาเลือกวันเกิด',
                onChanged: (d) => setState(() => _birthdate = d),
              ),
              const SizedBox(height: 40),
              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppConstants.primaryOf(context),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  ),
                  onPressed: _isLoading ? null : _updateProfile,
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text('บันทึกข้อมูล', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hintText,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        labelStyle: TextStyle(fontFamily: AppConstants.fontFamily, color: Theme.of(context).hintColor),
        prefixIcon: Icon(icon, color: AppConstants.primaryTextOf(context)),
        filled: true,
        fillColor: Theme.of(context).cardColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15), 
          borderSide: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: 0.1))
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15), 
          borderSide: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: 0.1))
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15), 
          borderSide: BorderSide(color: AppConstants.primaryTextOf(context), width: 2)
        ),
      ),
    );
  }
}
