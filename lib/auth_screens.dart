import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import 'home_screens.dart';
import 'constants.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'app_buttons.dart';
import 'birthdate_field.dart';
import 'hero_kit.dart';
import 'sak_art.dart';

// ============================================================
// ส่วนประกอบร่วมของหน้า Login / Register / ลืมรหัสผ่าน (mockup 02–04)
// ============================================================
InputDecoration _fieldDecoration(BuildContext context, String hint, {IconData? icon, Widget? suffix}) {
  final tk = context.sak;
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(fontFamily: AppConstants.fontFamily, color: tk.text3),
    prefixIcon: icon == null ? null : Icon(icon, size: 20, color: tk.text2),
    suffixIcon: suffix,
  );
}

final RegExp _emailPattern = RegExp(r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}$');

String? _validateEmail(String? value, AppProvider t) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return t.translate('กรอกอีเมล', 'Enter your email address');
  if (!_emailPattern.hasMatch(v)) return t.translate('รูปแบบอีเมลไม่ถูกต้อง (เช่น name@example.com)', 'Invalid email format (e.g. name@example.com)');
  return null;
}

void _snack(BuildContext context, String message, {bool error = true}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), backgroundColor: error ? AppConstants.errorColor : AppConstants.successColor),
  );
}

/// ปุ่ม/ข้อความลิงก์ "… ข้อความ **ลิงก์**" ที่กดได้ทั้งแถว (สูง ≥ 44)
class _BottomLink extends StatelessWidget {
  final String prefix;
  final String link;
  final VoidCallback? onTap;
  final double fontSize;
  const _BottomLink({required this.prefix, required this.link, this.onTap, this.fontSize = 15});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return TextButton(
      style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
      onPressed: onTap,
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: prefix, style: TextStyle(color: tk.text2, fontWeight: FontWeight.w400)),
          TextSpan(
            text: link,
            style: TextStyle(
              color: onTap == null ? tk.text3 : tk.primaryText,
              fontWeight: FontWeight.w700,
              decoration: TextDecoration.underline,
              decorationColor: tk.primaryText,
            ),
          ),
        ]),
        textAlign: TextAlign.center,
        style: TextStyle(fontFamily: AppConstants.fontFamily, fontSize: fontSize),
      ),
    );
  }
}

class _GoogleButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String label;
  const _GoogleButton({required this.onPressed, required this.label});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          backgroundColor: tk.surface,
          foregroundColor: tk.ink,
          side: BorderSide(color: tk.ring),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
        ),
        onPressed: onPressed,
        // สีแบรนด์ Google (ข้อยกเว้นของกฎ token)
        icon: const FaIcon(FontAwesomeIcons.google, size: 18, color: Color(0xFFDB4437)),
        label: Text(label),
      ),
    );
  }
}

// =========================================================================
// 02 · เข้าสู่ระบบ
// =========================================================================

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscure = true;

  // ฟังก์ชันเข้าสู่ระบบ
  Future<void> _login() async {
    final t = Provider.of<AppProvider>(context, listen: false);
    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);
      try {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
        );

        if (mounted) {
          _snack(context, t.translate('เข้าสู่ระบบสำเร็จ', 'Login Success'), error: false);
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const HomeScreen()));
        }
      } on FirebaseAuthException catch (e) {
        if (mounted) _snack(context, '${t.translate('เกิดข้อผิดพลาด', 'Error')}: ${e.message}');
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  // ฟังก์ชัน Login ด้วย Google
  Future<void> _signInWithGoogle() async {
    final t = Provider.of<AppProvider>(context, listen: false);
    setState(() => _isLoading = true);
    try {
      final GoogleSignInAccount? googleUser = await GoogleSignIn().signIn();
      final GoogleSignInAuthentication? googleAuth = await googleUser?.authentication;

      if (googleAuth != null) {
        final credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );
        UserCredential userCredential = await FirebaseAuth.instance.signInWithCredential(credential);
        await _ensureUserInFirestore(userCredential.user!);

        if (mounted) {
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const HomeScreen()));
        }
      }
    } catch (e) {
      if (mounted) _snack(context, '${t.translate('เข้าสู่ระบบด้วย Google ไม่สำเร็จ', 'Google Sign-In Error')}: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ตรวจสอบและสร้างข้อมูลผู้ใช้ใน Firestore หากยังไม่มี
  Future<void> _ensureUserInFirestore(User user) async {
    final userDoc = await FirebaseFirestore.instance.collection('USER').doc(user.uid).get();
    if (!userDoc.exists) {
      await FirebaseFirestore.instance.collection('USER').doc(user.uid).set({
        'User_ID': user.uid,
        'User_name': user.displayName ?? 'New User',
        'User_email': user.email ?? '',
        'User_balance': 0,
        'created_at': FieldValue.serverTimestamp(),
      });
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final t = Provider.of<AppProvider>(context);
    return HeroPage(
      heroHeight: 330,
      overlap: 48,
      hero: Column(
        children: [
          const SizedBox(height: 28),
          Mascot(pose: MascotPose.wave, size: 120, scale: 0.82, semanticLabel: t.translate('แรคคูนสักผ้าเจ้า', 'Sakphajao raccoon')),
          const SizedBox(height: 10),
          Text(t.translate('ยินดีต้อนรับกลับ', 'Welcome back'),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(height: 10),
          Text(t.translate('เข้าสู่ระบบเพื่อจองคิวและซักผ้า', 'Sign in to book a queue and wash'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted)),
        ],
      ),
      bottom: BottomCta(children: [
        _BottomLink(
          prefix: t.translate('ยังไม่มีบัญชี? ', "Don't have an account? "),
          link: t.translate('สมัครสมาชิก', 'Register'),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const RegisterScreen())),
        ),
      ]),
      children: [
        OverlapCard(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FieldLabel(t.translate('อีเมล', 'Email')),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  style: TextStyle(color: tk.ink),
                  autovalidateMode: AutovalidateMode.onUnfocus,
                  decoration: _fieldDecoration(context, 'name@example.com', icon: Icons.mail_outline_rounded),
                  validator: (v) => _validateEmail(v, t),
                ),
                const SizedBox(height: 14),
                FieldLabel(t.translate('รหัสผ่าน', 'Password')),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscure,
                  style: TextStyle(color: tk.ink),
                  autovalidateMode: AutovalidateMode.onUnfocus,
                  decoration: _fieldDecoration(
                    context,
                    t.translate('รหัสผ่าน', 'Password'),
                    icon: Icons.lock_outline_rounded,
                    suffix: IconButton(
                      tooltip: _obscure ? t.translate('แสดงรหัสผ่าน', 'Show password') : t.translate('ซ่อนรหัสผ่าน', 'Hide password'),
                      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20, color: tk.text2),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  validator: (value) => (value == null || value.isEmpty) ? t.translate('กรอกรหัสผ่าน', 'Enter your password') : null,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(44, 44), padding: const EdgeInsets.symmetric(horizontal: 4)),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => ForgotPasswordScreen(initialEmail: _emailController.text.trim())),
                    ),
                    child: Text(t.translate('ลืมรหัสผ่าน?', 'Forgot password?'),
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tk.primaryText)),
                  ),
                ),
                const SizedBox(height: 4),
                PrimaryButton(label: t.translate('เข้าสู่ระบบ', 'Sign in'), busy: _isLoading, onPressed: _login),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: Divider(color: tk.divider)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(t.translate('หรือ', 'or'), style: TextStyle(fontSize: 13, color: tk.text3)),
                    ),
                    Expanded(child: Divider(color: tk.divider)),
                  ],
                ),
                const SizedBox(height: 14),
                _GoogleButton(
                  label: t.translate('ดำเนินการต่อด้วย Google', 'Continue with Google'),
                  onPressed: _isLoading ? null : _signInWithGoogle,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// =========================================================================
// 03 · สมัครสมาชิก
// =========================================================================

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  DateTime? _birthdate;
  bool _isLoading = false;
  bool _obscure = true;
  bool _accepted = false;

  // ฟังก์ชันสมัครสมาชิกและบันทึกข้อมูลลง Firestore ตาม ER Diagram
  Future<void> _register() async {
    final t = Provider.of<AppProvider>(context, listen: false);
    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);
      try {
        // 1. สร้างบัญชีใน Firebase Auth
        UserCredential userCredential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
        );

        // 2. บันทึกข้อมูลลงตาราง USER ใน Firestore
        await FirebaseFirestore.instance.collection('USER').doc(userCredential.user!.uid).set({
          'User_ID': userCredential.user!.uid, // ใช้ UID ของ Firebase เป็น User_ID
          'User_name': _nameController.text.trim(),
          'User_email': _emailController.text.trim(),
          'User_phone': _phoneController.text.trim(),
          'User_balance': 0, // ค่าเริ่มต้นสำหรับกระเป๋าเงิน
          if (_birthdate != null) 'User_birthdate': Timestamp.fromDate(_birthdate!),
          'created_at': FieldValue.serverTimestamp(),
        });

        if (mounted) {
          _snack(context, t.translate('สมัครสมาชิกสำเร็จ!', 'Register Success!'), error: false);
          Navigator.pop(context); // กลับไปหน้า Login
        }
      } on FirebaseAuthException catch (e) {
        if (mounted) _snack(context, '${t.translate('เกิดข้อผิดพลาด', 'Error')}: ${e.message}');
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _comingSoon(AppProvider t) => _snack(context, t.translate('กำลังจัดทำเอกสารนี้', 'This document is coming soon'), error: false);

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final t = Provider.of<AppProvider>(context);
    const gap = SizedBox(height: 12);
    return HeroPage(
      heroHeight: 196,
      overlap: 36,
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeroTopBar(leading: HeroIconButton.back(context), title: t.translate('สมัครสมาชิก', 'Register')),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.translate('สร้างบัญชีสักผ้าเจ้า', 'Create your Sakphajao account'),
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white)),
                const SizedBox(height: 4),
                Text(t.translate('ใช้เวลาไม่ถึง 1 นาที แล้วจองคิวได้เลย', 'Takes less than a minute, then book right away'),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted)),
              ],
            ),
          ),
        ],
      ),
      bottom: BottomCta(children: [
        Semantics(
          checked: _accepted,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _accepted = !_accepted),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Checkbox(
                    value: _accepted,
                    onChanged: (v) => setState(() => _accepted = v ?? false),
                    activeColor: tk.primaryFill,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(t.translate('ยอมรับ ', 'I accept the '), style: TextStyle(fontSize: 13, color: tk.text2)),
                        GestureDetector(
                          onTap: () => _comingSoon(t),
                          child: Text(t.translate('ข้อกำหนดและเงื่อนไข', 'Terms & Conditions'),
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tk.primaryText, decoration: TextDecoration.underline, decorationColor: tk.primaryText)),
                        ),
                        Text(t.translate(' และ ', ' and '), style: TextStyle(fontSize: 13, color: tk.text2)),
                        GestureDetector(
                          onTap: () => _comingSoon(t),
                          child: Text(t.translate('นโยบายความเป็นส่วนตัว', 'Privacy Policy'),
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tk.primaryText, decoration: TextDecoration.underline, decorationColor: tk.primaryText)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        PrimaryButton(
          label: t.translate('สมัครสมาชิก', 'Register'),
          busy: _isLoading,
          onPressed: _accepted ? _register : null,
        ),
        _BottomLink(
          prefix: t.translate('มีบัญชีแล้ว? ', 'Already have an account? '),
          link: t.translate('เข้าสู่ระบบ', 'Sign in'),
          fontSize: 13,
          onTap: () => Navigator.pop(context),
        ),
      ]),
      children: [
        OverlapCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FieldLabel(t.translate('ชื่อที่แสดง', 'Display name')),
                TextFormField(
                  controller: _nameController,
                  style: TextStyle(color: tk.ink),
                  autovalidateMode: AutovalidateMode.onUnfocus,
                  decoration: _fieldDecoration(context, t.translate('ชื่อ-นามสกุล หรือชื่อเล่น', 'Your name'), icon: Icons.person_outline_rounded),
                  validator: (value) {
                    final v = value?.trim() ?? '';
                    if (v.isEmpty) return t.translate('กรอกชื่อที่แสดง', 'Enter your username');
                    if (v.length <= 5) return t.translate('ชื่อต้องยาวกว่า 5 ตัวอักษร', 'Username must be more than 5 characters');
                    return null;
                  },
                ),
                gap,
                FieldLabel(t.translate('อีเมล', 'Email')),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  style: TextStyle(color: tk.ink),
                  autovalidateMode: AutovalidateMode.onUnfocus,
                  decoration: _fieldDecoration(context, 'name@example.com', icon: Icons.mail_outline_rounded),
                  validator: (v) => _validateEmail(v, t),
                ),
                gap,
                FieldLabel(t.translate('เบอร์โทรศัพท์', 'Phone number')),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                  style: TextStyle(color: tk.ink),
                  autovalidateMode: AutovalidateMode.onUnfocus,
                  decoration: _fieldDecoration(context, t.translate('เช่น 0812345678', 'e.g. 0812345678'), icon: Icons.phone_outlined),
                  validator: (value) {
                    final v = value?.trim() ?? '';
                    if (v.isEmpty) return t.translate('กรอกเบอร์โทรศัพท์', 'Enter your phone number');
                    if (!RegExp(r'^[0-9]{10}$').hasMatch(v)) return t.translate('เบอร์โทรต้องมี 10 หลัก', 'Phone number must be 10 digits');
                    return null;
                  },
                ),
                gap,
                FieldLabel(t.translate('วันเกิด', 'Birthdate')),
                BirthdateField(
                  value: _birthdate,
                  label: t.translate('วันเกิด', 'Birthdate'),
                  hint: t.translate('เลือกวันเกิด', 'Select your birthdate'),
                  required: true,
                  requiredMessage: t.translate('เลือกวันเกิด', 'Select your birthdate'),
                  onChanged: (d) => setState(() => _birthdate = d),
                ),
                gap,
                FieldLabel(t.translate('รหัสผ่าน', 'Password')),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscure,
                  style: TextStyle(color: tk.ink),
                  autovalidateMode: AutovalidateMode.onUnfocus,
                  decoration: _fieldDecoration(
                    context,
                    t.translate('ตั้งรหัสผ่าน', 'Create a password'),
                    icon: Icons.lock_outline_rounded,
                    suffix: IconButton(
                      tooltip: _obscure ? t.translate('แสดงรหัสผ่าน', 'Show password') : t.translate('ซ่อนรหัสผ่าน', 'Hide password'),
                      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20, color: tk.text2),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  validator: (value) => (value == null || value.length < 6)
                      ? t.translate('รหัสผ่านต้องมีอย่างน้อย 6 ตัวอักษร', 'The password must be at least 6 characters long')
                      : null,
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 2),
                  child: Text(t.translate('อย่างน้อย 6 ตัวอักษร', 'At least 6 characters'),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: tk.text2)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// =========================================================================
// 04 · ลืมรหัสผ่าน — ส่งลิงก์รีเซ็ตรหัสผ่านไปที่อีเมล (Firebase Auth)
// =========================================================================
class ForgotPasswordScreen extends StatefulWidget {
  final String initialEmail;
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  static const _resendAfter = 60; // วินาที
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController = TextEditingController(text: widget.initialEmail);
  bool _isLoading = false;
  bool _sent = false;
  int _cooldown = 0;
  Timer? _timer;

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = _resendAfter);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() => _cooldown--);
      if (_cooldown <= 0) timer.cancel();
    });
  }

  Future<void> _sendResetLink() async {
    final t = Provider.of<AppProvider>(context, listen: false);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: _emailController.text.trim());
      if (mounted) {
        setState(() => _sent = true);
        _startCooldown();
      }
    } on FirebaseAuthException catch (e) {
      // user-not-found: แสดงผลสำเร็จเหมือนกัน เพื่อไม่เปิดเผยว่าอีเมลนี้มีบัญชีหรือไม่
      if (e.code == 'user-not-found') {
        if (mounted) {
          setState(() => _sent = true);
          _startCooldown();
        }
      } else if (mounted) {
        final message = switch (e.code) {
          'invalid-email' => t.translate('รูปแบบอีเมลไม่ถูกต้อง', 'Invalid email format'),
          'too-many-requests' => t.translate('ลองหลายครั้งเกินไป กรุณาลองใหม่ภายหลัง', 'Too many attempts. Please try again later'),
          'network-request-failed' => t.translate('ไม่มีการเชื่อมต่ออินเทอร์เน็ต', 'No internet connection'),
          _ => t.translate('ส่งอีเมลไม่สำเร็จ กรุณาลองใหม่', 'Could not send the email. Please try again'),
        };
        _snack(context, message);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final t = Provider.of<AppProvider>(context);
    final mmss = '${_cooldown ~/ 60}:${(_cooldown % 60).toString().padLeft(2, '0')}';
    return HeroPage(
      heroHeight: 318,
      overlap: 44,
      hero: Column(
        children: [
          HeroTopBar(leading: HeroIconButton.back(context)),
          const SizedBox(height: 4),
          SakArt.envelope(size: 150, semanticLabel: t.translate('ซองจดหมาย', 'Envelope')),
          const SizedBox(height: 8),
          Text(_sent ? t.translate('ส่งลิงก์แล้ว!', 'Link sent!') : t.translate('ลืมรหัสผ่าน?', 'Forgot password?'),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(height: 8),
          Text(
            _sent
                ? t.translate('ถ้ามีบัญชีนี้ เราส่งลิงก์ไปให้แล้ว', 'If the account exists, the link is on its way')
                : t.translate('ไม่เป็นไร เราส่งลิงก์ตั้งรหัสใหม่ไปที่อีเมลให้', "No worries — we'll email you a link to set a new password"),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted),
          ),
        ],
      ),
      bottom: BottomCta(children: [
        if (_sent) ...[
          Text(t.translate('ไม่ได้รับอีเมล? ลองดูในโฟลเดอร์สแปม', "Didn't get it? Check your spam folder"),
              textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: tk.text2, height: 1.6)),
          _cooldown > 0
              ? Text(t.translate('ส่งอีกครั้งได้ใน $mmss', 'Resend in $mmss'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tk.text3, fontFeatures: AppText.tabular))
              : _BottomLink(prefix: '', link: t.translate('ส่งอีกครั้ง', 'Resend email'), fontSize: 13, onTap: _isLoading ? null : _sendResetLink),
        ],
        _BottomLink(
          prefix: t.translate('จำรหัสได้แล้ว? ', 'Remembered it? '),
          link: t.translate('กลับไปเข้าสู่ระบบ', 'Back to sign in'),
          onTap: () => Navigator.pop(context),
        ),
      ]),
      children: [
        OverlapCard(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FieldLabel(t.translate('อีเมลที่ใช้สมัคร', 'Email you registered with')),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  style: TextStyle(color: tk.ink),
                  autovalidateMode: AutovalidateMode.onUnfocus,
                  decoration: _fieldDecoration(context, 'name@example.com'),
                  validator: (v) => _validateEmail(v, t),
                ),
                const SizedBox(height: 16),
                PrimaryButton(
                  label: t.translate('ส่งลิงก์ตั้งรหัสใหม่', 'Send reset link'),
                  busy: _isLoading,
                  onPressed: (_sent && _cooldown > 0) ? null : _sendResetLink,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.translate('หลังกดส่ง', 'After you send'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tk.text2)),
              const SizedBox(height: 14),
              _Steps3(
                labels: [
                  t.translate('เปิดอีเมล', 'Open email'),
                  t.translate('แตะลิงก์', 'Tap the link'),
                  t.translate('ตั้งรหัสใหม่', 'Set new password'),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// ขั้นตอน 1-2-3 (วงกลมตัวเลข + เส้นประ ไม่มีไอคอน)
class _Steps3 extends StatelessWidget {
  final List<String> labels;
  const _Steps3({required this.labels});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 15,
          child: FractionallySizedBox(
            widthFactor: 0.668,
            child: CustomPaint(size: const Size(double.infinity, 2), painter: _DashPainter(tk.ring)),
          ),
        ),
        Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Column(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == 0 ? tk.ink : tk.surface,
                        border: i == 0 ? null : Border.all(color: tk.ink, width: 2),
                      ),
                      child: Text('${i + 1}',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: i == 0 ? tk.surface : tk.ink)),
                    ),
                    const SizedBox(height: 6),
                    Text(labels[i], textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tk.ink)),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _DashPainter extends CustomPainter {
  final Color color;
  _DashPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 2;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, 1), Offset(x + 4, 1), p);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}
