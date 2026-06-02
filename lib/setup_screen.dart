import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:quest_lift/login.dart';
import 'package:quest_lift/widgets/base_scaffold.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usage_stats/usage_stats.dart';

class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final Map<String, bool> _permissions = {
    'location': false,
    'notification': false,
    // 'battery': false,
    'usage': false,
    'overlay': false,
  };

  late AnimationController _checkController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _checkInitialPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _checkController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkInitialPermissions();
    }
  }

  bool get _allGranted => _permissions.values.every((v) => v);

  Future<void> _checkInitialPermissions() async {
    final location = await Permission.location.isGranted;
    final notification = await Permission.notification.isGranted;
    // final battery = await Permission.ignoreBatteryOptimizations.isGranted;
    final usage = await UsageStats.checkUsagePermission() ?? false;
    final overlay = await Permission.systemAlertWindow.isGranted;

    if (mounted) {
      setState(() {
        _permissions['location'] = location;
        _permissions['notification'] = notification;
        // _permissions['battery'] = battery;
        _permissions['usage'] = usage;
        _permissions['overlay'] = overlay;
      });
      if (_allGranted) {
        _checkController.forward();
      }
    }
  }

  Future<void> _grantPermission(String key, dynamic permission) async {
    if (key == 'usage') {
      await UsageStats.grantUsagePermission();
    // } else if (permission is Permission && (permission == Permission.ignoreBatteryOptimizations ||
    //     permission == Permission.systemAlertWindow)) {
    //   await permission.request();
    } else if (permission is Permission) {
      final status = await permission.request();
      if (mounted) {
        setState(() {
          _permissions[key] = status.isGranted;
        });
        if (_allGranted) {
          _checkController.forward();
        }
      }
    }
  }

  void _showExplainer(
    String title,
    String description,
    IconData icon,
    String key,
    dynamic permission,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF1A1A2E), Color(0xFF0F001E)],
            ),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(30),
              topRight: Radius.circular(30),
            ),
            boxShadow: [
              BoxShadow(
                color: Color(0xFFB026FF),
                blurRadius: 30,
                spreadRadius: -15,
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(32, 12, 32, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 30),
                decoration: BoxDecoration(
                  color: Colors.white10,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: const Color(0xFFB026FF).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFFB026FF).withValues(alpha: 0.3),
                  ),
                ),
                child: Icon(icon, color: const Color(0xFFB026FF), size: 36),
              ),
              const SizedBox(height: 24),
              Text(
                title,
                textAlign: TextAlign.center,
                style: GoogleFonts.orbitron(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                description,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white60,
                  fontSize: 15,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 40),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                      ),
                      child: Text(
                        'DENY',
                        style: GoogleFonts.orbitron(
                          color: Colors.white38,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.5,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFB026FF).withValues(alpha: 0.4),
                            blurRadius: 15,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          _grantPermission(key, permission);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFB026FF),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                        child: Text(
                          'GRANT',
                          style: GoogleFonts.orbitron(
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );
  }

  Future<void> _completeSetup() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isSetupComplete', true);

    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) =>
            const LoginScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
        transitionDuration: const Duration(milliseconds: 1000),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BaseScaffold(
      showAiFab: false,
      backgroundColor: const Color(0xFF0B0616),
      body: Stack(
        children: [
          _buildBackgroundElements(),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 40),
                _buildHeader(),
                const SizedBox(height: 48),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    physics: const BouncingScrollPhysics(),
                    children: [
                      _buildPermissionCard(
                        'Location Protocol',
                        'Needed for Guild Presence Detection. We verify your location to unlock site-specific mission rewards.',
                        Icons.location_on_rounded,
                        'location',
                        Permission.location,
                      ),
                      _buildPermissionCard(
                        'Neural Alerts',
                        'Needed for Mission Briefings. Stay updated with real-time alarms and executive directives.',
                        Icons.notifications_active_rounded,
                        'notification',
                        Permission.notification,
                      ),
                      // _buildPermissionCard(
                      //   'Engine Stability',
                      //   'Required for Background Stability. Ensures Remote Locking and Meeting Mode stay active even in sleep mode.',
                      //   Icons.bolt_rounded,
                      //   'battery',
                      //   Permission.ignoreBatteryOptimizations,
                      // ),
                      _buildPermissionCard(
                        'Mission Monitoring',
                        'Used to track application usage during active missions to ensure Focus Protocol compliance.',
                        Icons.analytics_rounded,
                        'usage',
                        null,
                      ),
                      _buildPermissionCard(
                        'Focus Overlay',
                        'Essential for Focus Mode. Allows QuestLift to overlay and protect your focus during active missions.',
                        Icons.security_update_warning_rounded,
                        'overlay',
                        Permission.systemAlertWindow,
                      ),
                    ],
                  ),
                ),
                _buildFooterButton(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFB026FF).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFFB026FF).withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.shield_outlined,
                  color: Color(0xFFB026FF),
                  size: 14,
                ),
                const SizedBox(width: 8),
                Text(
                  'SYSTEM CORE INITIALIZATION',
                  style: GoogleFonts.orbitron(
                    color: const Color(0xFFB026FF),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Security Protocol',
            style: GoogleFonts.orbitron(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'QuestLift requires elevated clearances to maintain the Focus Paradox and prevent mission failure.',
            style: GoogleFonts.inter(
              color: Colors.white54,
              fontSize: 15,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBackgroundElements() {
    return Positioned.fill(
      child: Stack(
        children: [
          Positioned(
            top: -100,
            right: -50,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFB026FF).withValues(alpha: 0.08),
              ),
            ),
          ),
          Positioned(
            bottom: 100,
            left: -50,
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFB026FF).withValues(alpha: 0.05),
              ),
            ),
          ),
          Opacity(
            opacity: 0.1,
            child: CustomPaint(painter: GridPainter(), size: Size.infinite),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionCard(
    String title,
    String description,
    IconData icon,
    String key,
    dynamic permission,
  ) {
    bool isGranted = _permissions[key] ?? false;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 600),
      margin: const EdgeInsets.only(bottom: 20),
      curve: Curves.easeOutQuart,
      decoration: BoxDecoration(
        color: isGranted
            ? const Color(0xFF1A1A2E)
            : const Color(0xFF161622).withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isGranted
              ? const Color(0xFF00FFC2).withValues(alpha: 0.5)
              : Colors.white10,
          width: isGranted ? 2 : 1,
        ),
        boxShadow: isGranted
            ? [
                BoxShadow(
                  color: const Color(0xFF00FFC2).withValues(alpha: 0.1),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
              ]
            : [],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isGranted
              ? null
              : () => _showExplainer(title, description, icon, key, permission),
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.all(22.0),
            child: Row(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    if (isGranted)
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(seconds: 1),
                        builder: (context, value, child) {
                          return Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(
                                  0xFF00FFC2,
                                ).withValues(alpha: 1 - value),
                                width: 2,
                              ),
                            ),
                          );
                        },
                      ),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color:
                            (isGranted
                                    ? const Color(0xFF00FFC2)
                                    : const Color(0xFFB026FF))
                                .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        icon,
                        size: 24,
                        color: isGranted
                            ? const Color(0xFF00FFC2)
                            : const Color(0xFFB026FF),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.toUpperCase(),
                        style: GoogleFonts.orbitron(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isGranted ? 'PROTOCOL VERIFIED' : 'ACCESS PENDING',
                        style: GoogleFonts.orbitron(
                          color: isGranted
                              ? const Color(0xFF00FFC2)
                              : Colors.white38,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isGranted)
                  const Icon(
                    Icons.check_circle_rounded,
                    color: Color(0xFF00FFC2),
                    size: 32,
                  )
                else
                  const Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: Colors.white24,
                    size: 16,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFooterButton() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      child: Column(
        children: [
          if (!_allGranted)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                'Complete all protocols to proceed',
                style: GoogleFonts.inter(
                  color: Colors.white24,
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          AnimatedScale(
            scale: _allGranted ? 1.0 : 0.98,
            duration: const Duration(milliseconds: 400),
            child: Container(
              width: double.infinity,
              height: 64,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                boxShadow: _allGranted
                    ? [
                        BoxShadow(
                          color: const Color(0xFFB026FF).withValues(alpha: 0.4),
                          blurRadius: 25,
                          spreadRadius: -5,
                          offset: const Offset(0, 8),
                        ),
                      ]
                    : [],
              ),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _allGranted
                      ? const Color(0xFFB026FF)
                      : Colors.white.withValues(alpha: 0.05),
                  foregroundColor: _allGranted ? Colors.white : Colors.white12,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                onPressed: _allGranted ? _completeSetup : null,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'CONTINUE',
                      style: GoogleFonts.orbitron(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.5,
                      ),
                    ),
                    if (_allGranted) ...[
                      const SizedBox(width: 12),
                      const Icon(Icons.bolt_rounded, size: 18),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.1)
      ..strokeWidth = 0.5;

    const spacing = 40.0;
    for (double i = 0; i < size.width; i += spacing) {
      canvas.drawLine(Offset(i, 0), Offset(i, size.height), paint);
    }
    for (double i = 0; i < size.height; i += spacing) {
      canvas.drawLine(Offset(0, i), Offset(size.width, i), paint);
    }
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}
