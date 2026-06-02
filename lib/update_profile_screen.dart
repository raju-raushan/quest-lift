import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:quest_lift/dashboard.dart';
import 'widgets/shimmer_skeleton.dart';

class UpdateProfileScreen extends StatefulWidget {
  const UpdateProfileScreen({super.key});

  @override
  State<UpdateProfileScreen> createState() => _UpdateProfileScreenState();
}

class _UpdateProfileScreenState extends State<UpdateProfileScreen> {
  static const accent = Color(0xFF8B5CF6);
  static const bgColor = Color(0xFF0B0616);
  static const dangerColor = Colors.redAccent;
  static const neonGreen = Color(0xFF00FF9D);

  final _formKey = GlobalKey<FormState>();
  final _passwordFormKey = GlobalKey<FormState>();

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isSelfRole = false;
  bool _isMentor = false;

  // Basic Info
  final TextEditingController _codenameController = TextEditingController();
  String _playerClass = 'WANDERER';
  final List<String> _classes = ['SCHOLAR', 'ATHLETE', 'KNIGHT', 'WANDERER'];

  // Location
  final TextEditingController _stateController = TextEditingController();
  final TextEditingController _cityController = TextEditingController();

  // Social & Team
  final TextEditingController _guildController = TextEditingController();
  final TextEditingController _mottoController = TextEditingController();
  final TextEditingController _guildIdController = TextEditingController();
  String? _selectedGuild;
  bool _showOtherField = false;

  // Password Update
  final TextEditingController _currentPasswordController =
      TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (doc.exists) {
        final data = doc.data()!;
        if (mounted) {
          setState(() {
            _codenameController.text = data['codename'] ?? data['name'] ?? '';
            _playerClass = (data['playerClass'] ?? 'WANDERER').toString().toUpperCase();
            if (!_classes.contains(_playerClass)) {
              _playerClass = 'WANDERER';
            }
            _stateController.text = data['state'] ?? '';
            _cityController.text = data['city'] ?? '';
            final userGuild =
                data['guildName'] ?? data['guild'] ?? data['orgName'] ?? '';
            _guildController.text = userGuild;
            _selectedGuild = userGuild;
            _mottoController.text = data['motto'] ?? '';
            _guildIdController.text = data['guildId'] ?? '';
            final role = data['role'] ?? 'student';
            _isSelfRole = role == 'self';
            _isMentor = ['faculty', 'coach', 'manager'].contains(role);
          });
        }
      }
    } catch (e) {
      debugPrint("Error loading profile: $e");
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final guildName = _selectedGuild == 'Other'
            ? _guildController.text.trim()
            : (_selectedGuild ?? '');

        // Use set with merge: true instead of update to handle missing documents
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set({
              'codename': _codenameController.text.trim(),
              'playerClass': _playerClass,
              'state': _stateController.text.trim(),
              'city': _cityController.text.trim(),
              'guild': guildName,
              'guildName': guildName,
              'motto': _mottoController.text.trim(),
              'guildId': _guildIdController.text.trim(),
              'orgName': _guildIdController.text.trim(),
            }, SetOptions(merge: true));

        // If 'Other' was used, maybe add to global guilds
        if (_isMentor && _selectedGuild == 'Other' && guildName.isNotEmpty) {
          await FirebaseFirestore.instance
              .collection('guilds')
              .doc(guildName)
              .set({
                'name': guildName,
                'createdAt': FieldValue.serverTimestamp(),
              }, SetOptions(merge: true));
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Profile Updated successfully!"),
              backgroundColor: neonGreen,
              behavior: SnackBarBehavior.floating,
            ),
          );
          // Notify the live dashboard to re-initialise its guild tracking
          // so that the location stream, ranking queries, and presence badge
          // all reflect the newly selected guild immediately.
          DashboardContent.globalKey.currentState?.refreshGuildTracking();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("Error saving profile: $e"),
              backgroundColor: dangerColor,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
    if (mounted) setState(() => _isSaving = false);
  }

  Future<void> _updatePassword() async {
    if (!_passwordFormKey.currentState!.validate()) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.email == null) return;

    setState(() => _isSaving = true);
    try {
      // Re-authenticate
      final cred = EmailAuthProvider.credential(
        email: user.email!,
        password: _currentPasswordController.text,
      );
      await user.reauthenticateWithCredential(cred);

      // Update password
      await user.updatePassword(_newPasswordController.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Password updated successfully!"),
            backgroundColor: neonGreen,
            behavior: SnackBarBehavior.floating,
          ),
        );
        _currentPasswordController.clear();
        _newPasswordController.clear();
        _confirmPasswordController.clear();
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message ?? "Authentication failed."),
            backgroundColor: dangerColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _forgotPassword() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.email == null) return;

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: user.email!);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Password reset email sent!"),
            backgroundColor: accent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error: $e"),
            backgroundColor: dangerColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _deleteAccountConfirm() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1E),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: dangerColor),
        ),
        title: Row(
          children: [
            const Icon(LucideIcons.alertTriangle, color: dangerColor),
            const SizedBox(width: 8),
            Text(
              "DANGER ZONE",
              style: GoogleFonts.orbitron(
                color: dangerColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: const Text(
          "Are you sure you want to delete your account? This action is permanent and cannot be undone.",
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              "CANCEL",
              style: TextStyle(color: Colors.white54),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: dangerColor),
            onPressed: () async {
              Navigator.pop(context);
              await _performDeleteAccount();
            },
            child: const Text(
              "DELETE ACCOUNT",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _performDeleteAccount() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .delete();
      await user.delete();
      if (mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
      }
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                "Please log out and log back in to delete your account.",
              ),
              backgroundColor: dangerColor,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("Error deleting account: ${e.message}"),
              backgroundColor: dangerColor,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  InputDecoration _inputDecor(String label, {IconData? icon}) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white54),
      prefixIcon: icon != null ? Icon(icon, color: accent, size: 20) : null,
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.05),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.white12),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: accent),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: dangerColor),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: dangerColor),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: bgColor,
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: SecurityProtocolSkeleton(),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft, color: accent),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          "PROFILE_SETUP",
          style: GoogleFonts.orbitron(
            color: Colors.white,
            letterSpacing: 2,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Basic Info Fields
            _buildSectionHeader(
              "OPERATOR IDENTIFICATION",
              LucideIcons.fingerprint,
            ),
            Form(
              key: _formKey,
              child: Column(
                children: [
                  TextFormField(
                    controller: _codenameController,
                    style: const TextStyle(color: Colors.white),
                    decoration: _inputDecor(
                      "Codename / Username",
                      icon: LucideIcons.user,
                    ),
                    validator: (val) => val == null || val.trim().isEmpty
                        ? 'Codename required'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _playerClass,
                    dropdownColor: const Color(0xFF1A1A1E),
                    style: const TextStyle(
                      color: accent,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: _inputDecor(
                      "Player Class",
                      icon: LucideIcons.swords,
                    ),
                    items: _classes
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _playerClass = val);
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _stateController,
                          style: const TextStyle(color: Colors.white),
                          decoration: _inputDecor(
                            "State",
                            icon: LucideIcons.map,
                          ),
                          validator: (val) => val == null || val.trim().isEmpty
                              ? 'Required'
                              : null,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextFormField(
                          controller: _cityController,
                          style: const TextStyle(color: Colors.white),
                          decoration: _inputDecor(
                            "City",
                            icon: LucideIcons.mapPin,
                          ),
                          validator: (val) => val == null || val.trim().isEmpty
                              ? 'Required'
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // 2. Social & Team
                  if (!_isSelfRole) ...[
                    _buildSectionHeader(
                      "SOCIAL & ALLIANCES",
                      LucideIcons.network,
                    ),
                    StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('guilds')
                          .snapshots(),
                      builder: (context, snapshot) {
                        final guilds = snapshot.hasData
                            ? snapshot.data!.docs.map((doc) => doc.id).toList()
                            : <String>[];
                        
                        if (_isMentor && !guilds.contains('Other')) {
                          guilds.add('Other');
                        }

                        // If current selection is NOT in the global list,
                        // and we haven't manually set it to something else,
                        // and user is NOT a mentor, we might need to fallback.
                        bool currentInList = guilds.contains(_selectedGuild);

                        return Column(
                          children: [
                            DropdownButtonFormField<String>(
                              initialValue: currentInList ? _selectedGuild : 'Other',
                              dropdownColor: const Color(0xFF1A1A1E),
                              style: const TextStyle(color: accent),
                              decoration: _inputDecor(
                                "Select Guild",
                                icon: LucideIcons.shield,
                              ),
                              items: guilds.map((guild) {
                                return DropdownMenuItem<String>(
                                  value: guild,
                                  child: Text(guild),
                                );
                              }).toList(),
                              onChanged: (val) {
                                setState(() {
                                  _selectedGuild = val;
                                  _showOtherField = (val == 'Other');
                                });
                              },
                            ),
                            if (_showOtherField || !currentInList)
                              Column(
                                children: [
                                  const SizedBox(height: 16),
                                  TextFormField(
                                    controller: _guildController,
                                    style: const TextStyle(color: Colors.white),
                                    decoration: _inputDecor(
                                      "Guild Name (Manual)",
                                      icon: LucideIcons.edit3,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _guildIdController,
                      style: const TextStyle(color: Colors.white),
                      maxLength: 50,
                      decoration: _inputDecor(
                        "Guild ID (Max 50 chars)",
                        icon: LucideIcons.messageSquare,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _mottoController,
                      style: const TextStyle(color: Colors.white),
                      maxLength: 50,
                      decoration: _inputDecor(
                        "Player Motto (Max 50 chars)",
                        icon: LucideIcons.messageSquare,
                      ),
                    ),
                    const SizedBox(height: 24),
                  ] else ...[
                    TextFormField(
                      controller: _mottoController,
                      style: const TextStyle(color: Colors.white),
                      maxLength: 50,
                      decoration: _inputDecor(
                        "Player Motto (Max 50 chars)",
                        icon: LucideIcons.messageSquare,
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: neonGreen.withValues(alpha: 0.9),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _isSaving ? null : _saveProfile,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.black,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(LucideIcons.save, color: Colors.black),
                      label: Text(
                        _isSaving ? "SYNCING..." : "SAVE PROFILE DATA",
                        style: GoogleFonts.orbitron(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 48),

            // 3. Security & Recovery
            _buildSectionHeader("SECURITY PROTOCOLS", LucideIcons.lock),
            Form(
              key: _passwordFormKey,
              child: Column(
                children: [
                  TextFormField(
                    controller: _currentPasswordController,
                    obscureText: true,
                    style: const TextStyle(color: Colors.white),
                    decoration: _inputDecor(
                      "Current Password",
                      icon: LucideIcons.key,
                    ),
                    validator: (val) => val == null || val.isEmpty
                        ? 'Required for change'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _newPasswordController,
                    obscureText: true,
                    style: const TextStyle(color: Colors.white),
                    decoration: _inputDecor(
                      "New Password",
                      icon: LucideIcons.lock,
                    ),
                    validator: (val) => val != null && val.length < 6
                        ? 'Min 6 characters'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _confirmPasswordController,
                    obscureText: true,
                    style: const TextStyle(color: Colors.white),
                    decoration: _inputDecor(
                      "Confirm New Password",
                      icon: LucideIcons.checkCircle,
                    ),
                    validator: (val) {
                      if (val != _newPasswordController.text) {
                        return 'Passwords do not match';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            side: const BorderSide(color: accent),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _forgotPassword,
                          child: const Text(
                            "FORGOT PWD?",
                            style: TextStyle(color: accent, fontSize: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accent.withValues(alpha: 0.8),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _isSaving ? null : _updatePassword,
                          child: const Text(
                            "UPDATE PASSWORD",
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 48),

            // 4. Danger Zone
            _buildSectionHeader(
              "DANGER ZONE",
              LucideIcons.alertTriangle,
              color: dangerColor,
            ),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: dangerColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: dangerColor.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Deleting your account will permanently wipe out all your quests, XP, badges, and guild associations. This cannot be undone.",
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: dangerColor,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _deleteAccountConfirm,
                      icon: const Icon(LucideIcons.trash2, color: Colors.white),
                      label: Text(
                        "DELETE ACCOUNT",
                        style: GoogleFonts.orbitron(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(
    String title,
    IconData icon, {
    Color color = accent,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Text(
            title,
            style: GoogleFonts.orbitron(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Divider(color: color.withValues(alpha: 0.3))),
        ],
      ),
    );
  }
}
