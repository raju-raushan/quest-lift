import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:quest_lift/admin_dashboard.dart';
import 'package:quest_lift/admin_geo_picker.dart';

import 'services/auth_service.dart';
import 'start.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  CONSTANTS
// ─────────────────────────────────────────────────────────────────────────────

const _bg = Color(0xFF0B0616);
const _surface = Color(0xFF130D22);
const _card = Color(0xFF1A1230);
const _accent = Color(0xFF8B5CF6);
const _danger = Color(0xFFFF4C6A);

/// Admin-only secret code that unlocks the "Mentor" role.
/// This is now the fixed access code.
const _mentorPasscode = 'QUEST_ADMIN_2026';

// ─────────────────────────────────────────────────────────────────────────────
//  PERSONA  DATA
// ─────────────────────────────────────────────────────────────────────────────

enum _Persona { academician, athlete, industrialist, self }

class _PersonaInfo {
  final _Persona persona;
  final String name;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final Color glow;
  final String learnerLabel; // e.g. "Student"
  final String mentorLabel; // e.g. "Faculty"
  final String orgHint; // hint text for the institution field

  const _PersonaInfo({
    required this.persona,
    required this.name,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.glow,
    required this.learnerLabel,
    required this.mentorLabel,
    required this.orgHint,
  });
}

const _personas = [
  _PersonaInfo(
    persona: _Persona.academician,
    name: 'Academician',
    subtitle: 'Pursue knowledge & mastery',
    icon: Icons.school_rounded,
    accent: Color(0xFF7C3AED),
    glow: Color(0xFF9D5FFF),
    learnerLabel: 'Student',
    mentorLabel: 'Faculty / Professor',
    orgHint: 'College / University name',
  ),
  _PersonaInfo(
    persona: _Persona.athlete,
    name: 'Athlete',
    subtitle: 'Forge strength & discipline',
    icon: Icons.sports_score_rounded,
    accent: Color(0xFF059669),
    glow: Color(0xFF34D399),
    learnerLabel: 'Trainee / Player',
    mentorLabel: 'Coach / Trainer',
    orgHint: 'Club / Academy / Institution',
  ),
  _PersonaInfo(
    persona: _Persona.industrialist,
    name: 'Industrialist',
    subtitle: 'Build systems & lead teams',
    icon: Icons.business_center_rounded,
    accent: Color(0xFFD97706),
    glow: Color(0xFFFBBF24),
    learnerLabel: 'Employee / Intern',
    mentorLabel: 'Manager / HR',
    orgHint: 'Company / Organisation name',
  ),
  _PersonaInfo(
    persona: _Persona.self,
    name: 'Self',
    subtitle: 'Solo progression & growth',
    icon: Icons.person_rounded,
    accent: Color(0xFF3B82F6),
    glow: Color(0xFF60A5FA),
    learnerLabel: 'Individual Explorer',
    mentorLabel: 'Administrator', // Not really used for self
    orgHint: 'None',
  ),
];

// ─────────────────────────────────────────────────────────────────────────────
//  WIDGET
// ─────────────────────────────────────────────────────────────────────────────

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen>
    with TickerProviderStateMixin {
  // ── Step tracking ───────────────────────────────────────────────────────
  // Step 0: persona selection
  // Step 1: role selection (learner / mentor)
  // Step 2: registration form
  int _step = 0;

  // ── Persona & role ───────────────────────────────────────────────────────
  _PersonaInfo? _persona;
  bool? _isMentor; // true = mentor, false = learner

  // ── Form controllers ─────────────────────────────────────────────────────
  final _codenameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _orgCtrl = TextEditingController();
  final _stateCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _accessCodeCtrl = TextEditingController();
  final _latCtrl = TextEditingController();
  final _lngCtrl = TextEditingController();
  final _radiusCtrl = TextEditingController(text: '50');

  bool _obscurePassword = true;
  bool _isLoading = false;

  // -- Guild Dropdown logic ------------------------------------------------
  String? _selectedGuild;
  bool _showOtherField = false;

  final _authService = AuthService();

  // ── Animation ────────────────────────────────────────────────────────────
  late final AnimationController _shimmerCtrl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();

  @override
  void dispose() {
    _codenameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _orgCtrl.dispose();
    _stateCtrl.dispose();
    _cityCtrl.dispose();
    _accessCodeCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _radiusCtrl.dispose();
    _shimmerCtrl.dispose();
    super.dispose();
  }

  // ─── Navigation ───────────────────────────────────────────────────────────

  void _back() {
    if (_step == 0) {
      Navigator.of(context).pop();
    } else {
      setState(() => _step--);
    }
  }

  void _selectPersona(_PersonaInfo p) {
    setState(() {
      _persona = p;
      _step = 1;
    });
  }

  void _selectRole(bool isMentor) {
    setState(() {
      _isMentor = isMentor;
      _step = 2;
    });
  }

  // ─── Submit ───────────────────────────────────────────────────────────────

  Future<void> _submit() async {
    // Validate mentor passcode
    if (_isMentor == true) {
      if (_accessCodeCtrl.text.trim() != _mentorPasscode) {
        _snack('Invalid Organisation Access Code.', isError: true);
        return;
      }
    }

    // Validate required fields
    final missing = [
      _codenameCtrl.text.trim().isEmpty,
      _emailCtrl.text.trim().isEmpty,
      _passwordCtrl.text.trim().isEmpty,
      (_persona!.persona != _Persona.self &&
          ((_isMentor == true || _showOtherField)
              ? _orgCtrl.text.trim().isEmpty
              : (_selectedGuild == null || _selectedGuild!.isEmpty))),
      _stateCtrl.text.trim().isEmpty,
      _cityCtrl.text.trim().isEmpty,
    ].any((e) => e);

    if (missing) {
      _snack('All fields are required.', isError: true);
      return;
    }

    if (_passwordCtrl.text.trim().length < 6) {
      _snack('Password must be at least 6 characters.', isError: true);
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Duplicate Email Check
      final emailValue = _emailCtrl.text.trim();
      final emailInUse = await _authService.checkEmailExists(emailValue);
      if (emailInUse) {
        _snack(
          'This email is already registered. Please login.',
          isError: true,
        );
        setState(() => _isLoading = false);
        return;
      }
    } catch (e) {
      debugPrint("Email pre-check error: $e");
      setState(() => _isLoading = false);
      _snack('Error during email validation: $e', isError: true);
      return;
    }

    try {
      final role = _isMentor == true
          ? _mentorRoleKey(_persona!.persona)
          : _learnerRoleKey(_persona!.persona);

      final user = await _authService.signUpWithEmail(
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text.trim(),
        codename: _codenameCtrl.text.trim(),
        country: 'India',
        state: _stateCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        playerClass: _persona!.name.toLowerCase(),
        role: role,
        orgName: _persona!.persona == _Persona.self
            ? 'Self'
            : (_isMentor == true || _showOtherField)
            ? _orgCtrl.text.trim()
            : (_selectedGuild ?? ''),
        orgCity: _cityCtrl.text.trim(),
        geoLat: double.tryParse(_latCtrl.text),
        geoLng: double.tryParse(_lngCtrl.text),
        geoRadius: double.tryParse(_radiusCtrl.text),
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (user != null) {
        _snack('Identity Synced Successfully ⚡');
        if (_isMentor == true) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
          );
        } else {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const QuestLiftSplash()),
          );
        }
      } else {
        _snack('Registration failed. Try again.', isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _snack('Error: $e', isError: true);
    }
  }

  // ── Role key helpers ─────────────────────────────────────────────────────

  String _learnerRoleKey(_Persona p) => switch (p) {
    _Persona.academician => 'student',
    _Persona.athlete => 'trainee',
    _Persona.industrialist => 'employee',
    _Persona.self => 'self',
  };

  String _mentorRoleKey(_Persona p) => switch (p) {
    _Persona.academician => 'faculty',
    _Persona.athlete => 'coach',
    _Persona.industrialist => 'manager',
    _Persona.self => 'self',
  };

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: TextStyle(
            color: isError ? _danger : Colors.greenAccent,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: _surface,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: Stack(
        children: [
          _buildBackground(),
          SafeArea(
            child: Column(
              children: [
                _buildTopBar(),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position:
                            Tween<Offset>(
                              begin: const Offset(0.06, 0),
                              end: Offset.zero,
                            ).animate(
                              CurvedAnimation(
                                parent: anim,
                                curve: Curves.easeOutCubic,
                              ),
                            ),
                        child: child,
                      ),
                    ),
                    child: switch (_step) {
                      0 => _buildStep0(key: const ValueKey(0)),
                      1 => _buildStep1(key: const ValueKey(1)),
                      _ => _buildStep2(key: const ValueKey(2)),
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Background ───────────────────────────────────────────────────────────

  Widget _buildBackground() {
    final accent = _persona?.accent ?? _accent;
    return Positioned.fill(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 600),
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topRight,
            radius: 1.2,
            colors: [accent.withValues(alpha: .18), _bg, _bg],
          ),
        ),
      ),
    );
  }

  // ─── Top bar ──────────────────────────────────────────────────────────────

  Widget _buildTopBar() {
    final labels = ['CHOOSE PERSONA', 'SELECT ROLE', 'IDENTITY SYNC'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 24, 0),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white60,
              size: 20,
            ),
            onPressed: _back,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'STEP ${_step + 1} / 3 — ${labels[_step]}',
                  style: GoogleFonts.orbitron(
                    color: Colors.white38,
                    fontSize: 10,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: (_step + 1) / 3,
                  backgroundColor: Colors.white10,
                  valueColor: AlwaysStoppedAnimation(
                    _persona?.accent ?? _accent,
                  ),
                  minHeight: 3,
                  borderRadius: BorderRadius.circular(4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  //  STEP 0 — PERSONA SELECTION
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Widget _buildStep0({Key? key}) {
    return SingleChildScrollView(
      key: key,
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Create Your',
            style: GoogleFonts.orbitron(
              color: Colors.white54,
              fontSize: 14,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Avatar',
            style: GoogleFonts.orbitron(
              color: Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Choose the path that defines your journey',
            style: TextStyle(color: Colors.white38, fontSize: 13),
          ),
          const SizedBox(height: 36),
          ..._personas.map(
            (p) => Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _PersonaCard(info: p, onTap: () => _selectPersona(p)),
            ),
          ),
        ],
      ),
    );
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  //  STEP 1 — ROLE SELECTION
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Widget _buildStep1({Key? key}) {
    final p = _persona!;
    return SingleChildScrollView(
      key: key,
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Persona badge
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: .15),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.accent.withValues(alpha: .4)),
                ),
                child: Icon(p.icon, color: p.accent, size: 26),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    style: GoogleFonts.orbitron(
                      color: p.accent,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    p.subtitle,
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 36),
          Text(
            'Are you a…',
            style: GoogleFonts.orbitron(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Choose your relationship with this domain',
            style: TextStyle(color: Colors.white38, fontSize: 13),
          ),
          const SizedBox(height: 28),
          // Learner card
          _RoleCard(
            title: 'Learner',
            subtitle: p.learnerLabel,
            description:
                'You are growing, learning, and building skills in this domain.',
            icon: Icons.auto_stories_rounded,
            accent: p.accent,
            onTap: () => _selectRole(false),
          ),
          const SizedBox(height: 16),
          // Mentor card
          if (p.persona != _Persona.self)
            _RoleCard(
              title: 'Mentor',
              subtitle: p.mentorLabel,
              description:
                  'You guide, train, or manage others. Requires organisation access code.',
              icon: Icons.psychology_rounded,
              accent: const Color(0xFFEC4899),
              badge: 'RESTRICTED',
              onTap: () => _selectRole(true),
            ),
        ],
      ),
    );
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  //  STEP 2 — REGISTRATION FORM
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Widget _buildStep2({Key? key}) {
    final p = _persona!;
    final accent = p.accent;
    final roleName = _isMentor == true ? p.mentorLabel : p.learnerLabel;

    return SingleChildScrollView(
      key: key,
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: .15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: accent.withValues(alpha: .4)),
                ),
                child: Row(
                  children: [
                    Icon(p.icon, color: accent, size: 14),
                    const SizedBox(width: 6),
                    Text(
                      '${p.name} · $roleName',
                      style: TextStyle(
                        color: accent,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Identity Sync',
            style: GoogleFonts.orbitron(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Fill in your credentials to initialise',
            style: TextStyle(color: Colors.white38, fontSize: 13),
          ),
          const SizedBox(height: 28),

          // ── Mentor Access Code (conditional) ────────────────────────────
          if (_isMentor == true) ...[
            _sectionLabel(
              'ORGANISATION ACCESS CODE',
              Icons.lock_rounded,
              color: _danger,
            ),
            const SizedBox(height: 8),
            _field(
              controller: _accessCodeCtrl,
              hint: 'e.g. QUEST_ADMIN_2026',
              icon: Icons.vpn_key_rounded,
              accent: _danger,
              // NOT obscured — user must see their code clearly
              // to avoid typos from autocorrect
              obscure: false,
              textCapitalization: TextCapitalization.characters,
              enableSuggestions: false,
              autocorrect: false,
            ),
            Container(
              margin: const EdgeInsets.only(top: 8, bottom: 20),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _danger.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _danger.withValues(alpha: .3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: _danger, size: 14),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Mentor access is restricted. Contact your organisation admin for the code.',
                      style: TextStyle(
                        color: _danger.withValues(alpha: .8),
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // ── Codename ────────────────────────────────────────────────────
          _sectionLabel('CODENAME', Icons.person_4_rounded, color: accent),
          const SizedBox(height: 8),
          _field(
            controller: _codenameCtrl,
            hint: 'Your digital alias',
            icon: Icons.badge_rounded,
            accent: accent,
          ),
          const SizedBox(height: 20),

          // ── Guild / Org ──────────────────────────────────────────────────
          if (p.persona != _Persona.self) ...[
            _sectionLabel(
              'GUILD',
              Icons.account_balance_rounded,
              color: accent,
            ),
            const SizedBox(height: 8),

            StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('guilds').snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'Error sync: ${snapshot.error}',
                      style: const TextStyle(color: _danger, fontSize: 11),
                    ),
                  );
                }

                if (!snapshot.hasData &&
                    snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(8.0),
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                }

                // Filter out 'Other / Create New' if it somehow exists in the DB
                final guilds = snapshot.data!.docs
                    .map((doc) => doc.id)
                    .where((id) => id != 'Other / Create New')
                    .toList();

                // Only mentors can create new guilds
                if (_isMentor == true) {
                  guilds.add('Other / Create New');
                }

                if (guilds.isEmpty && _isMentor != true) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: .06),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: accent.withValues(alpha: .2)),
                    ),
                    child: const Text(
                      'No available guilds found.',
                      style: TextStyle(color: Colors.white24, fontSize: 13),
                    ),
                  );
                }

                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .06),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: accent.withValues(alpha: .2)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButtonFormField<String>(
                      initialValue: _selectedGuild,
                      hint: const Text(
                        'Select your guild',
                        style: TextStyle(color: Colors.white24, fontSize: 13),
                      ),
                      dropdownColor: _surface,
                      borderRadius: BorderRadius.circular(16),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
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
                          _showOtherField = val == 'Other / Create New';
                        });
                      },
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        prefixIcon: Icon(
                          Icons.corporate_fare_rounded,
                          color: Colors.white38,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            if (_showOtherField) ...[
              const SizedBox(height: 12),
              _field(
                controller: _orgCtrl,
                hint: p.orgHint, // Use the persona-specific hint
                icon: Icons.edit_note_rounded,
                accent: accent,
              ),
            ],
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text(
                'Used for guild-based rankings and leaderboards',
                style: TextStyle(color: Colors.white24, fontSize: 10),
              ),
            ),
            
            if (_isMentor == true || _showOtherField) ...[
               const SizedBox(height: 20),
              _sectionLabel('GUILD LOCATION TARGET', Icons.my_location_rounded, color: accent),
              Theme(
                data: ThemeData.dark().copyWith(
                   inputDecorationTheme: const InputDecorationTheme(
                      fillColor: _surface,
                   ),
                ),
                child: AdminGeoSection(
                   latCtrl: _latCtrl,
                   lngCtrl: _lngCtrl,
                   radiusCtrl: _radiusCtrl,
                ),
              ),
            ],
            const SizedBox(height: 20),
          ],

          // ── State & City ─────────────────────────────────────────────────
          _sectionLabel('LOCATION', Icons.location_on_rounded, color: accent),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _field(
                  controller: _stateCtrl,
                  hint: 'State',
                  icon: Icons.map_rounded,
                  accent: accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _field(
                  controller: _cityCtrl,
                  hint: 'City',
                  icon: Icons.location_city_rounded,
                  accent: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── Email ────────────────────────────────────────────────────────
          _sectionLabel(
            'COMM-LINK EMAIL',
            Icons.alternate_email_rounded,
            color: accent,
          ),
          const SizedBox(height: 8),
          _field(
            controller: _emailCtrl,
            hint: 'node@nexus.com',
            icon: Icons.email_outlined,
            accent: accent,
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 20),

          // ── Password ─────────────────────────────────────────────────────
          _sectionLabel(
            'SECURE UPLINK KEY',
            Icons.shield_rounded,
            color: accent,
          ),
          const SizedBox(height: 8),
          _field(
            controller: _passwordCtrl,
            hint: '••••••••',
            icon: Icons.lock_outline_rounded,
            accent: accent,
            obscure: _obscurePassword,
            suffixButton: IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_off_rounded
                    : Icons.visibility_rounded,
                color: Colors.white38,
                size: 20,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
          ),
          const SizedBox(height: 32),

          // ── Submit button ────────────────────────────────────────────────
          _SubmitButton(isLoading: _isLoading, accent: accent, onTap: _submit),
          const SizedBox(height: 20),

          // ── Google fallback ──────────────────────────────────────────────
          Center(
            child: TextButton.icon(
              onPressed: _isLoading ? null : _googleSignUp,
              icon: const Text(
                'G',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              label: Text(
                'Continue with Google',
                style: TextStyle(color: Colors.white38, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Google sign-up shortcut ───────────────────────────────────────────────

  Future<void> _googleSignUp() async {
    setState(() => _isLoading = true);
    final user = await _authService.signInWithGoogle();
    if (!mounted) return;
    setState(() => _isLoading = false);
    if (user != null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const QuestLiftSplash()),
      );
    } else {
      _snack('Google sign-in cancelled or failed.', isError: true);
    }
  }

  // ─── Small helpers ────────────────────────────────────────────────────────

  Widget _sectionLabel(String text, IconData icon, {Color? color}) {
    return Row(
      children: [
        Icon(icon, color: color ?? _accent, size: 13),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            color: (color ?? _accent).withValues(alpha: .8),
            fontSize: 10,
            letterSpacing: 2,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    required Color accent,
    bool obscure = false,
    Widget? suffixButton,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
    bool enableSuggestions = true,
    bool autocorrect = true,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      enableSuggestions: enableSuggestions,
      autocorrect: autocorrect,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white24, fontSize: 13),
        prefixIcon: Icon(icon, color: accent.withValues(alpha: .6), size: 18),
        suffixIcon: suffixButton,
        filled: true,
        fillColor: _card,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white12),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: accent, width: 1.8),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  SUB-WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

class _PersonaCard extends StatefulWidget {
  final _PersonaInfo info;
  final VoidCallback onTap;

  const _PersonaCard({required this.info, required this.onTap});

  @override
  State<_PersonaCard> createState() => _PersonaCardState();
}

class _PersonaCardState extends State<_PersonaCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.info;
    return GestureDetector(
      onTapDown: (_) => setState(() => _hovered = true),
      onTapUp: (_) {
        setState(() => _hovered = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _hovered ? p.accent.withValues(alpha: .15) : _card,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: _hovered ? p.accent.withValues(alpha: .7) : Colors.white10,
            width: _hovered ? 1.5 : 1,
          ),
          boxShadow: _hovered
              ? [
                  BoxShadow(
                    color: p.glow.withValues(alpha: .25),
                    blurRadius: 24,
                    spreadRadius: 2,
                  ),
                ]
              : [],
        ),
        child: Row(
          children: [
            // Icon with gradient bg
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    p.accent.withValues(alpha: .3),
                    p.glow.withValues(alpha: .1),
                  ],
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: p.accent.withValues(alpha: .4)),
              ),
              child: Icon(p.icon, color: p.glow, size: 30),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    style: GoogleFonts.orbitron(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    p.subtitle,
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  // Role pills
                  Wrap(
                    spacing: 6,
                    children: [
                      _pill(p.learnerLabel, p.accent),
                      _pill(p.mentorLabel, const Color(0xFFEC4899)),
                    ],
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: Colors.white24, size: 22),
          ],
        ),
      ),
    );
  }

  Widget _pill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: .3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _RoleCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final String description;
  final IconData icon;
  final Color accent;
  final String? badge;
  final VoidCallback onTap;

  const _RoleCard({
    required this.title,
    required this.subtitle,
    required this.description,
    required this.icon,
    required this.accent,
    required this.onTap,
    this.badge,
  });

  @override
  State<_RoleCard> createState() => _RoleCardState();
}

class _RoleCardState extends State<_RoleCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _pressed ? widget.accent.withValues(alpha: .12) : _card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _pressed
                ? widget.accent.withValues(alpha: .6)
                : Colors.white10,
            width: _pressed ? 1.5 : 1,
          ),
          boxShadow: _pressed
              ? [
                  BoxShadow(
                    color: widget.accent.withValues(alpha: .2),
                    blurRadius: 20,
                  ),
                ]
              : [],
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: widget.accent.withValues(alpha: .15),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: widget.accent.withValues(alpha: .3)),
              ),
              child: Icon(widget.icon, color: widget.accent, size: 26),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        widget.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (widget.badge != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _danger.withValues(alpha: .15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: _danger.withValues(alpha: .4),
                            ),
                          ),
                          child: Text(
                            widget.badge!,
                            style: TextStyle(
                              color: _danger,
                              fontSize: 8,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.subtitle,
                    style: TextStyle(
                      color: widget.accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.description,
                    style: TextStyle(
                      color: Colors.white38,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios_rounded,
              color: Colors.white24,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _SubmitButton extends StatelessWidget {
  final bool isLoading;
  final Color accent;
  final VoidCallback onTap;

  const _SubmitButton({
    required this.isLoading,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 56,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [accent, accent.withValues(alpha: .7)],
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: .4),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Center(
          child: isLoading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2.5,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.flash_on_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'INITIALIZE QUEST',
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
