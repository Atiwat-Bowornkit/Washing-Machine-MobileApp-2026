import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'home_screens.dart';
import 'constants.dart';
import 'app_tokens.dart';
import 'app_buttons.dart';
import 'birthdate_field.dart';

// ============================================================
// ส่วนประกอบร่วมของหน้า Login / Register (ใช้ design token เดียวกับทั้งแอป)
// ============================================================
InputDecoration _authDecoration(BuildContext context, String label, IconData icon) {
  final tk = context.sak;
  return InputDecoration(
    labelText: label,
    labelStyle: TextStyle(fontFamily: AppConstants.fontFamily, color: tk.text3),
    prefixIcon: Icon(icon, color: tk.primaryText),
  );
}

final RegExp _emailPattern = RegExp(r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}$');

String? _validateEmail(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Enter your email address';
  if (!_emailPattern.hasMatch(v)) return 'Invalid email format (e.g. name@example.com)';
  return null;
}

class _AuthHeader extends StatelessWidget {
  final IconData icon;
  final String? logoAsset; // ถ้าใส่จะแสดงโลโก้แทนไอคอน
  final String title;
  final String subtitle;
  const _AuthHeader({required this.icon, this.logoAsset, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return Column(
      children: [
        if (logoAsset != null)
          ClipOval(child: Image.asset(logoAsset!, width: 110, height: 110, fit: BoxFit.cover))
        else
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(shape: BoxShape.circle, color: tk.soft),
            child: Icon(icon, size: 40, color: tk.primaryText),
          ),
        const SizedBox(height: AppSpace.lg),
        Text(title, textAlign: TextAlign.center, style: AppText.h1.copyWith(color: tk.ink)),
        const SizedBox(height: AppSpace.xs),
        Text(subtitle, textAlign: TextAlign.center, style: AppText.body.copyWith(color: tk.text2)),
      ],
    );
  }
}

class _AuthCard extends StatelessWidget {
  final Widget child;
  const _AuthCard({required this.child});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return Container(
      padding: const EdgeInsets.all(AppSpace.xl),
      decoration: BoxDecoration(
        color: tk.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: tk.isDark ? Border.all(color: tk.divider) : null,
        boxShadow: AppShadow.cardOf(context),
      ),
      child: child,
    );
  }
}

class _GoogleButton extends StatelessWidget {
  final VoidCallback? onPressed;
  const _GoogleButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          foregroundColor: tk.ink,
          side: BorderSide(color: tk.divider),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
        ),
        onPressed: onPressed,
        icon: const FaIcon(FontAwesomeIcons.google, size: 18, color: Color(0xFFDB4437)),
        label: const Text('Continue with Google'),
      ),
    );
  }
}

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

  // ฟังก์ชันเข้าสู่ระบบ
  Future<void> _login() async {
    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);
      try {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
        );
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Login Success'), backgroundColor: Colors.green),
          );
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const HomeScreen()));
        }
      } on FirebaseAuthException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: ${e.message}'), backgroundColor: Colors.red),
          );
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  // ฟังก์ชัน Login ด้วย Google
  Future<void> _signInWithGoogle() async {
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Google Sign-In Error: $e'), backgroundColor: Colors.red),
        );
      }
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
    return Scaffold(
      backgroundColor: tk.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: AppSpace.gutterOf(context), vertical: AppSpace.xxl),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const _AuthHeader(
                    icon: Icons.local_laundry_service_rounded,
                    logoAsset: 'assets/images/logo_round.png',
                    title: 'SakPhaJaw',
                    subtitle: 'Sign in to continue',
                  ),
                  const SizedBox(height: AppSpace.xxxl),
                  _AuthCard(
                    child: Column(
                      children: [
                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          style: TextStyle(color: tk.ink),
                          autovalidateMode: AutovalidateMode.onUnfocus,
                          decoration: _authDecoration(context, 'Email', Icons.email_outlined),
                          validator: _validateEmail,
                        ),
                        const SizedBox(height: AppSpace.lg),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: true,
                          style: TextStyle(color: tk.ink),
                          autovalidateMode: AutovalidateMode.onUnfocus,
                          decoration: _authDecoration(context, 'Password', Icons.lock_outline_rounded),
                          validator: (value) => (value == null || value.isEmpty) ? 'Enter your password' : null,
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: InlineLinkButton(
                            link: 'Forgot password?',
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => ForgotPasswordScreen(initialEmail: _emailController.text.trim()),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpace.lg),
                        PrimaryButton(label: 'Login', busy: _isLoading, onPressed: _login),
                        const SizedBox(height: AppSpace.xl),
                        Row(
                          children: [
                            const Expanded(child: Divider()),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
                              child: Text('OR', style: AppText.small.copyWith(color: tk.text3)),
                            ),
                            const Expanded(child: Divider()),
                          ],
                        ),
                        const SizedBox(height: AppSpace.xl),
                        _GoogleButton(onPressed: _isLoading ? null : _signInWithGoogle),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  InlineLinkButton(
                    prefix: "Don't have an account? ",
                    link: 'Register',
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const RegisterScreen())),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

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

  // ฟังก์ชันสมัครสมาชิกและบันทึกข้อมูลลง Firestore ตาม ER Diagram
  Future<void> _register() async {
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
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Register Success!'), backgroundColor: Colors.green),
          );
          Navigator.pop(context); // กลับไปหน้า Login
        }
      } on FirebaseAuthException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: ${e.message}'), backgroundColor: Colors.red),
          );
        }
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

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return Scaffold(
      backgroundColor: tk.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(AppSpace.gutterOf(context), AppSpace.sm, AppSpace.gutterOf(context), 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: RoundIconButton(
                  icon: Icons.chevron_left_rounded,
                  tooltip: 'Back',
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: AppSpace.gutterOf(context), vertical: AppSpace.xxl),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const _AuthHeader(
                          icon: Icons.person_add_alt_1_rounded,
                          logoAsset: 'assets/images/logo_round.png',
                          title: 'Register',
                          subtitle: 'Create your SakPhaJaw account',
                        ),
                        const SizedBox(height: AppSpace.xxxl),
                        _AuthCard(
                          child: Column(
                            children: [
                              TextFormField(
                                controller: _nameController,
                                style: TextStyle(color: tk.ink),
                                autovalidateMode: AutovalidateMode.onUnfocus,
                                decoration: _authDecoration(context, 'Username', Icons.person_outline_rounded),
                                validator: (value) {
                                  final v = value?.trim() ?? '';
                                  if (v.isEmpty) return 'Enter your username';
                                  if (v.length <= 5) return 'Username must be more than 5 characters';
                                  return null;
                                },
                              ),
                              const SizedBox(height: AppSpace.lg),
                              TextFormField(
                                controller: _emailController,
                                keyboardType: TextInputType.emailAddress,
                                style: TextStyle(color: tk.ink),
                                autovalidateMode: AutovalidateMode.onUnfocus,
                                decoration: _authDecoration(context, 'Email', Icons.email_outlined),
                                validator: _validateEmail,
                              ),
                              const SizedBox(height: AppSpace.lg),
                              TextFormField(
                                controller: _phoneController,
                                keyboardType: TextInputType.phone,
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                                style: TextStyle(color: tk.ink),
                                autovalidateMode: AutovalidateMode.onUnfocus,
                                decoration: _authDecoration(context, 'Phone number', Icons.phone_android_outlined),
                                validator: (value) {
                                  final v = value?.trim() ?? '';
                                  if (v.isEmpty) return 'Enter your phone number';
                                  if (!RegExp(r'^[0-9]{10}$').hasMatch(v)) return 'Phone number must be 10 digits';
                                  return null;
                                },
                              ),
                              const SizedBox(height: AppSpace.lg),
                              BirthdateField(
                                value: _birthdate,
                                label: 'Birthdate',
                                required: true,
                                onChanged: (d) => setState(() => _birthdate = d),
                              ),
                              const SizedBox(height: AppSpace.lg),
                              TextFormField(
                                controller: _passwordController,
                                obscureText: true,
                                style: TextStyle(color: tk.ink),
                                autovalidateMode: AutovalidateMode.onUnfocus,
                                decoration: _authDecoration(context, 'Password', Icons.lock_outline_rounded),
                                validator: (value) =>
                                    (value == null || value.length < 6) ? 'The password must be at least 6 characters long' : null,
                              ),
                              const SizedBox(height: AppSpace.xxl),
                              PrimaryButton(label: 'Confirm registration', busy: _isLoading, onPressed: _register),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =========================================================================

/// ลืมรหัสผ่าน: ส่งลิงก์รีเซ็ตรหัสผ่านไปที่อีเมล (Firebase Auth)
class ForgotPasswordScreen extends StatefulWidget {
  final String initialEmail;
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController = TextEditingController(text: widget.initialEmail);
  bool _isLoading = false;
  bool _sent = false;

  Future<void> _sendResetLink() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: _emailController.text.trim());
      if (mounted) setState(() => _sent = true);
    } on FirebaseAuthException catch (e) {
      // user-not-found: แสดงผลสำเร็จเหมือนกัน เพื่อไม่เปิดเผยว่าอีเมลนี้มีบัญชีหรือไม่
      if (e.code == 'user-not-found') {
        if (mounted) setState(() => _sent = true);
      } else if (mounted) {
        final message = switch (e.code) {
          'invalid-email' => 'Invalid email format',
          'too-many-requests' => 'Too many attempts. Please try again later',
          'network-request-failed' => 'No internet connection',
          _ => 'Could not send the email. Please try again',
        };
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return Scaffold(
      backgroundColor: tk.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(AppSpace.gutterOf(context), AppSpace.sm, AppSpace.gutterOf(context), 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: RoundIconButton(
                  icon: Icons.chevron_left_rounded,
                  tooltip: 'Back',
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: AppSpace.gutterOf(context), vertical: AppSpace.xxl),
                  child: _sent ? _buildSent(tk) : _buildForm(tk),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm(SakTokens tk) {
    return Form(
      key: _formKey,
      child: Column(
        children: [
          const _AuthHeader(
            icon: Icons.lock_reset_rounded,
            title: 'Forgot password?',
            subtitle: "Enter your email and we'll send you a link to reset your password",
          ),
          const SizedBox(height: AppSpace.xxxl),
          _AuthCard(
            child: Column(
              children: [
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  style: TextStyle(color: tk.ink),
                  autovalidateMode: AutovalidateMode.onUnfocus,
                  decoration: _authDecoration(context, 'Email', Icons.email_outlined),
                  validator: _validateEmail,
                ),
                const SizedBox(height: AppSpace.xxl),
                PrimaryButton(label: 'Send reset link', busy: _isLoading, onPressed: _sendResetLink),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSent(SakTokens tk) {
    return Column(
      children: [
        const _AuthHeader(
          icon: Icons.mark_email_read_outlined,
          title: 'Check your email',
          subtitle: 'If an account exists for this email, we sent a link to reset your password. '
              'Check your spam folder if you don\'t see it',
        ),
        const SizedBox(height: AppSpace.xxxl),
        _AuthCard(
          child: Column(
            children: [
              Text(
                _emailController.text.trim(),
                textAlign: TextAlign.center,
                style: AppText.title.copyWith(color: tk.ink),
              ),
              const SizedBox(height: AppSpace.xl),
              PrimaryButton(label: 'Back to login', onPressed: () => Navigator.pop(context)),
              const SizedBox(height: AppSpace.sm),
              SoftButton(label: 'Resend email', onPressed: () => setState(() => _sent = false)),
            ],
          ),
        ),
      ],
    );
  }
}
