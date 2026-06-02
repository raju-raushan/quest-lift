import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:quest_lift/dashboard.dart';
import 'package:quest_lift/admin_dashboard.dart';
import 'package:quest_lift/self_dashboard.dart';

class SetPasswordScreen extends StatefulWidget {
  final User user;
  final Map<String, dynamic> initialData;

  const SetPasswordScreen({
    super.key,
    required this.user,
    required this.initialData,
  });

  @override
  State<SetPasswordScreen> createState() => _SetPasswordScreenState();
}

class _SetPasswordScreenState extends State<SetPasswordScreen> {
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _isLoading = false;
  bool _obscure = true;

  static const _bg = Color(0xFF0B0616);
  static const _accent = Color(0xFF8B5CF6);
  static const _card = Color(0xFF1A1230);

  Future<void> _submit() async {
    final password = _passCtrl.text.trim();
    if (password.length < 6) {
      _snack('Password must be at least 6 characters.', isError: true);
      return;
    }
    if (password != _confirmCtrl.text.trim()) {
      _snack('Passwords do not match.', isError: true);
      return;
    }

    setState(() => _isLoading = true);

    try {
      // 1. Link or update password for the Google user
      await widget.user.updatePassword(password);

      // 2. Create the Firestore document
      final data = Map<String, dynamic>.from(widget.initialData);
      data['uid'] = widget.user.uid;
      data['email'] = widget.user.email;
      data['createdAt'] = FieldValue.serverTimestamp();

      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.user.uid)
          .set(data, SetOptions(merge: true));

      // 3. Redirect based on role
      if (!mounted) return;

      final role = data['role']?.toString().toLowerCase() ?? 'student';
      final isAdmin =
          role == 'admin' ||
          role == 'faculty' ||
          role == 'coach' ||
          role == 'manager';

      if (role == 'self') {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => SelfDashboardScreen()),
          (route) => false,
        );
      } else if (isAdmin) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => AdminDashboardScreen()),
          (route) => false,
        );
      } else {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const MainNavigationWrapper()),
          (route) => false,
        );
      }
    } catch (e) {
      _snack('Error setting password: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.redAccent.withValues(alpha: 0.8) : _accent,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'NEURAL LINK // ENCRYPT',
                style: GoogleFonts.orbitron(
                  color: _accent,
                  fontSize: 12,
                  letterSpacing: 2,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Protect Your Identity',
                style: GoogleFonts.orbitron(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Please set a secure password for your QuestLift account. This allows you to login directly without Google in the future.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.6),
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 48),

              _field(
                controller: _passCtrl,
                hint: 'New Password',
                icon: Icons.lock_outline_rounded,
                obscure: _obscure,
                suffixButton: IconButton(
                  icon: Icon(
                    _obscure ? Icons.visibility_off : Icons.visibility,
                    color: Colors.white38,
                    size: 18,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              const SizedBox(height: 20),
              _field(
                controller: _confirmCtrl,
                hint: 'Confirm Password',
                icon: Icons.lock_outline_rounded,
                obscure: _obscure,
              ),

              const SizedBox(height: 40),

              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                    elevation: 10,
                    shadowColor: _accent.withValues(alpha: 0.4),
                  ),
                  onPressed: _isLoading ? null : _submit,
                  child: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          'FINALIZE LINK',
                          style: GoogleFonts.orbitron(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool obscure = false,
    Widget? suffixButton,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        style: const TextStyle(color: Colors.white, fontSize: 13),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: Colors.white24),
          prefixIcon: Icon(icon, color: _accent, size: 20),
          suffixIcon: suffixButton,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 16,
          ),
        ),
      ),
    );
  }
}
