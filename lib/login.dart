import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:quest_lift/admin_dashboard.dart';
import 'package:quest_lift/registration.dart';
import 'package:quest_lift/widgets/base_scaffold.dart';

import 'dashboard.dart';
import 'self_dashboard.dart';
import 'services/auth_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  DESIGN TOKENS
// ─────────────────────────────────────────────────────────────────────────────
const _bg = Color(0xFF0B0616);
const _card = Color(0xFF1A1230);
const _accent = Color(0xFF8B5CF6);
const _danger = Color(0xFFFF4C6A);

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _obscurePass = true;
  bool _isLoading = false;
  bool _isAdmin = false; // Checkbox state

  final _authService = AuthService();

  late final AnimationController _pulseCtrl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
    lowerBound: 0.6,
    upperBound: 1.0,
  )..repeat(reverse: true);

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  // ─── Actions ─────────────────────────────────────────────────────────────

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final user = await _authService.loginWithEmail(
        _emailCtrl.text.trim(),
        _passwordCtrl.text.trim(),
      );

      if (!mounted) return;

      if (user != null) {
        final userDataDoc = await _authService.getUserData();
        if (!mounted) return;
        final userData = userDataDoc?.data() as Map<String, dynamic>?;
        final role = userData?['role'] ?? 'student';

        setState(() => _isLoading = false);

        final mentorRoles = ['faculty', 'coach', 'manager'];

        // Check if user requested admin login and has admin permissions
        if (_isAdmin && mentorRoles.contains(role)) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
            (r) => false,
          );
        } else if (!_isAdmin && !mentorRoles.contains(role)) {
          // Standard user login or Self login
          if (role == 'self') {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (_) => const SelfDashboardScreen()),
              (r) => false,
            );
          } else {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (_) => MainNavigationWrapper()),
              (r) => false,
            );
          }
        } else if (_isAdmin && !mentorRoles.contains(role)) {
          _snack(
            'Access Denied: You do not have Admin privileges.',
            isError: true,
          );
        } else {
          // Admin trying to login via standard portal
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
            (r) => false,
          );
        }
      } else {
        setState(() => _isLoading = false);
        _snack('Access Denied — invalid credentials.', isError: true);
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      debugPrint("Login FirebaseAuthException: ${e.code} - ${e.message}");
      setState(() => _isLoading = false);
      
      bool isAppCheckError = e.code == 'unauthorized' || 
                             e.code == 'app-check-failed' || 
                             (e.message != null && e.message!.contains('App Check'));
                             
      if (isAppCheckError) {
        _snack(
          'Security verification failed. Please ensure you are using the official app.',
          isError: true,
        );
      } else {
        _snack(e.message ?? 'Login failed.', isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _snack('An unexpected error occurred.', isError: true);
    }
  }

  Future<void> _googleLogin() async {
    setState(() => _isLoading = true);
    try {
      final user = await _authService.signInWithGoogle();
      if (!mounted) return;

      if (user != null) {
        final userDataDoc = await _authService.getUserData();
        if (!mounted) return;
        final userData = userDataDoc?.data() as Map<String, dynamic>?;
        final role = userData?['role'] ?? 'student';

        setState(() => _isLoading = false);

        final mentorRoles = ['faculty', 'coach', 'manager'];

        if (mentorRoles.contains(role)) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
            (r) => false,
          );
        } else if (role == 'self') {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const SelfDashboardScreen()),
            (r) => false,
          );
        } else {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => MainNavigationWrapper()),
            (r) => false,
          );
        }
      } else {
        setState(() => _isLoading = false);
        _snack('Google sync failed or cancelled.', isError: true);
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      debugPrint("Google Login FirebaseAuthException: ${e.code} - ${e.message}");
      setState(() => _isLoading = false);
      
      bool isAppCheckError = e.code == 'unauthorized' || 
                             e.code == 'app-check-failed' || 
                             (e.message != null && e.message!.contains('App Check'));

      if (isAppCheckError) {
        _snack(
          'Security verification failed. Please ensure you are using the official app.',
          isError: true,
        );
      } else {
        _snack(e.message ?? 'Google sync failed.', isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _snack('Google login failed.', isError: true);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: TextStyle(
            color: isError ? _danger : Colors.greenAccent,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: _card,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BaseScaffold(
      showAiFab: false,
      backgroundColor: _bg,
      body: Stack(
        children: [
          _buildGlow(),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 60),
                    _buildLogo(),
                    const SizedBox(height: 32),
                    _buildTitle(),
                    const SizedBox(height: 48),
                    _label('IDENTITY UPLINK', Icons.alternate_email_rounded),
                    const SizedBox(height: 8),
                    _inputField(
                      controller: _emailCtrl,
                      hint: 'node@nexus.com',
                      icon: Icons.person_outline_rounded,
                      keyboardType: TextInputType.emailAddress,
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Email is required'
                          : null,
                    ),
                    const SizedBox(height: 20),
                    _label('ACCESS KEY', Icons.shield_rounded),
                    const SizedBox(height: 8),
                    _inputField(
                      controller: _passwordCtrl,
                      hint: '••••••••',
                      icon: Icons.lock_outline_rounded,
                      obscure: _obscurePass,
                      suffix: IconButton(
                        icon: Icon(
                          _obscurePass
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          color: Colors.white38,
                          size: 20,
                        ),
                        onPressed: () =>
                            setState(() => _obscurePass = !_obscurePass),
                      ),
                      validator: (v) => (v == null || v.isEmpty)
                          ? 'Password is required'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    _buildAdminCheckbox(),
                    const SizedBox(height: 32),
                    _PrimaryButton(
                      isLoading: _isLoading,
                      label: _isAdmin
                          ? 'INITIALIZE ADMIN LOGIN'
                          : 'INITIATE LOGIN',
                      icon: _isAdmin
                          ? Icons.admin_panel_settings_rounded
                          : Icons.bolt_rounded,
                      onTap: _login,
                    ),
                    const SizedBox(height: 24),
                    _buildDivider(),
                    const SizedBox(height: 24),
                    _SocialButton(
                      label: 'Continue with Google',
                      icon: Icons.public_rounded,
                      onTap: _isLoading ? null : _googleLogin,
                    ),
                    const SizedBox(height: 40),
                    _buildRegisterLink(),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGlow() {
    return Positioned(
      top: -100,
      right: -80,
      child: AnimatedBuilder(
        animation: _pulseCtrl,
        builder: (_, __) => Container(
          width: 400,
          height: 400,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                _accent.withValues(alpha: _pulseCtrl.value * 0.2),
                Colors.transparent,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLogo() {
    return Center(
      child: AnimatedBuilder(
        animation: _pulseCtrl,
        builder: (_, child) => Container(
          width: 90,
          height: 90,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            color: _card,
            boxShadow: [
              BoxShadow(
                color: _accent.withValues(alpha: _pulseCtrl.value * 0.4),
                blurRadius: 30,
                spreadRadius: 2,
              ),
            ],
            border: Border.all(color: _accent.withValues(alpha: 0.3), width: 1.5),
          ),
          child: child,
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Image.asset(
            'assets/images/appLogo.png',
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }

  Widget _buildTitle() {
    return Column(
      children: [
        Center(
          child: Text(
            'QUESTLIFT',
            style: GoogleFonts.orbitron(
              color: Colors.white,
              fontSize: 32,
              fontWeight: FontWeight.bold,
              letterSpacing: 6,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            'NEURAL INTERFACE LOGIN',
            style: GoogleFonts.orbitron(
              color: _accent,
              fontSize: 10,
              letterSpacing: 4,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAdminCheckbox() {
    return Theme(
      data: ThemeData(unselectedWidgetColor: Colors.white24),
      child: CheckboxListTile(
        title: Text(
          "Access Admin Terminal",
          style: TextStyle(
            color: _isAdmin ? _accent : Colors.white54,
            fontSize: 13,
            fontWeight: _isAdmin ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        value: _isAdmin,
        activeColor: _accent,
        checkColor: Colors.white,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        onChanged: (bool? value) {
          setState(() {
            _isAdmin = value ?? false;
          });
        },
      ),
    );
  }

  Widget _buildDivider() {
    return Row(
      children: [
        const Expanded(child: Divider(color: Colors.white10, thickness: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'PROTOCOL INTERCONNECT',
            style: GoogleFonts.orbitron(
              color: Colors.white24,
              fontSize: 9,
              letterSpacing: 2,
            ),
          ),
        ),
        const Expanded(child: Divider(color: Colors.white10, thickness: 1)),
      ],
    );
  }

  Widget _buildRegisterLink() {
    return Center(
      child: Column(
        children: [
          Text(
            'New explorer detected?',
            style: TextStyle(color: Colors.white38, fontSize: 13),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const RegistrationScreen()),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _accent.withValues(alpha: 0.5)),
              ),
              child: Text(
                'CREATE NEW IDENTITY',
                style: GoogleFonts.orbitron(
                  color: _accent,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String text, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: _accent.withValues(alpha: 0.7), size: 14),
        const SizedBox(width: 8),
        Text(
          text,
          style: GoogleFonts.orbitron(
            color: _accent.withValues(alpha: 0.7),
            fontSize: 10,
            letterSpacing: 2,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _inputField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool obscure = false,
    Widget? suffix,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      validator: validator,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white12, fontSize: 14),
        prefixIcon: Icon(icon, color: _accent.withValues(alpha: 0.4), size: 20),
        suffixIcon: suffix,
        filled: true,
        fillColor: _card.withValues(alpha: 0.5),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 18,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: _accent, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: _danger, width: 1.5),
        ),
        errorStyle: const TextStyle(color: _danger, fontSize: 12),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final bool isLoading;
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  const _PrimaryButton({
    required this.isLoading,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 60,
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [_accent, _accent.withValues(alpha: 0.7)]),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: _accent.withValues(alpha: 0.4),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Center(
          child: isLoading
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 3,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: Colors.white, size: 22),
                    const SizedBox(width: 12),
                    Text(
                      label,
                      style: GoogleFonts.orbitron(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        letterSpacing: 2,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _SocialButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  const _SocialButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        height: 54,
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white70, size: 22),
            const SizedBox(width: 12),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
