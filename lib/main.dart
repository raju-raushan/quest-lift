import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quest_lift/setup_screen.dart';
import 'package:quest_lift/start.dart';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lottie/lottie.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:quest_lift/admin_dashboard.dart';
import 'package:quest_lift/services/notification_service.dart';
import 'package:quest_lift/services/alarm_service.dart';
import 'package:quest_lift/alarm_screen.dart';
import 'package:quest_lift/widgets/base_scaffold.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';
import 'package:quest_lift/widgets/shimmer_skeleton.dart';

import 'dashboard.dart';
import 'firebase_options.dart';
import 'focus_screen.dart';
import 'login.dart';
import 'self_dashboard.dart';
import 'services/workmanager_service.dart';

void main() async {
  // 1. Ensure Flutter engine is ready before calling native code (Firebase)
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize notifications & alarms (Initialization only, no permission requests here)
  await NotificationService.initialize();
  await AlarmService.initialize();

  // Pick up pre-launch notifications
  final NotificationAppLaunchDetails? launchDetails = 
          await FlutterLocalNotificationsPlugin().getNotificationAppLaunchDetails();
  String? initialPayload;
  if (launchDetails?.didNotificationLaunchApp ?? false) {
    initialPayload = launchDetails?.notificationResponse?.payload;
  }

  // ── Smart Boot: detect if this is a fresh process start ──────────────────
  // We use SharedPreferences to track whether the Dart isolate has already
  // completed a full startup cycle. If the key exists, the process has been
  // alive (warm start from Recent Apps); otherwise it's a cold start.
  final prefs = await SharedPreferences.getInstance();
  final bool isWarmStart = prefs.getBool('_processAlive') == true;
  // Mark the process as alive immediately so the next warm start is detected.
  await prefs.setBool('_processAlive', true);

  // 2. Initialize Firebase
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // 2.0 Enable Firestore Offline Persistence & Unlimited Cache
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );

  // 2.1 Initialize Firebase App Check
  await FirebaseAppCheck.instance.activate(
    providerAndroid: kDebugMode ? const AndroidDebugProvider() : const AndroidPlayIntegrityProvider(),
    providerApple: const AppleDeviceCheckProvider(),
  );

  // Enable auto-refresh of tokens
  await FirebaseAppCheck.instance.setTokenAutoRefreshEnabled(true);

  if (kDebugMode) {
    debugPrint("Firebase App Check: Debug Mode Active");
  }

  // 3. Persist auth across browser sessions (web only; mobile persists by default)
  if (kIsWeb) {
    await FirebaseAuth.instance.setPersistence(Persistence.LOCAL);
  } else if (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS) {
    // 4. Initialize Workmanager for background tasks (mobile only)
    WorkmanagerService.initialize();
    WorkmanagerService.registerDeadlineCheck();
  }

  // 5. Run the App
  runApp(MyApp(initialPayload: initialPayload, isWarmStart: isWarmStart));
}

class MyApp extends StatefulWidget {
  final String? initialPayload;
  /// True when the app is resuming from Recent Apps (warm start).
  /// When true, the splash screen is skipped.
  final bool isWarmStart;
  const MyApp({super.key, this.initialPayload, this.isWarmStart = false});

  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    
    // If the app was launched from the alarm background notification
    if (widget.initialPayload != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navigateToAlarmScreen(widget.initialPayload!);
      });
    }

    // Listen for alarms while the app is running
    AlarmService.alarmPayloadStream.stream.listen((payload) {
      _navigateToAlarmScreen(payload);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // No-op: we no longer maintain a separate background overlay.
    // The foreground service notification already keeps the session visible.
  }

  void _navigateToAlarmScreen(String payload) {
    final parts = payload.split('|SPLIT|');
    final questId = parts.isNotEmpty ? parts[0] : payload;
    final title = parts.length > 1 ? parts[1] : 'Mission ID: $questId';

    MyApp.navigatorKey.currentState?.push(
      MaterialPageRoute(
        builder: (_) => AlarmScreen(
          alarmId: questId.hashCode, // Use consistent ID
          questId: questId,
          questTitle: title,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return WithForegroundTask(
      child: MaterialApp(
        navigatorKey: MyApp.navigatorKey,
        debugShowCheckedModeBanner: false,
        // Smart Boot: skip splash on warm start (app already in Recent Apps)
        home: widget.isWarmStart ? const AuthWrapper() : const QuestLiftSplash(),
        routes: {
          '/focus': (context) => const FocusScreen(),
          '/auth': (context) => const AuthWrapper(),
        },
      ),
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const BaseScaffold(
            backgroundColor: Color(0xFF0B0616),
            body: DashboardSkeleton(),
          );
        }

        final user = snapshot.data;

        if (user != null) {
          return StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .snapshots(),
            builder: (context, roleSnapshot) {
              if (roleSnapshot.connectionState == ConnectionState.waiting) {
                return const BaseScaffold(
                  backgroundColor: Color(0xFF0B0616),
                  body: DashboardSkeleton(),
                );
              }

              if (roleSnapshot.hasData && roleSnapshot.data!.exists) {
                final data = roleSnapshot.data!.data() as Map<String, dynamic>;
                final role = data['role'] ?? 'student';
                final mentorRoles = ['faculty', 'coach', 'manager'];

                if (mentorRoles.contains(role)) {
                  return const AdminDashboardScreen();
                } else if (role == 'self') {
                  return const SelfDashboardScreen();
                }
              }

              return const MainNavigationWrapper();
            },
          );
        }

        // User not logged in: Check if setup is complete
        return FutureBuilder<bool>(
          future: SharedPreferences.getInstance()
              .then((prefs) => prefs.getBool('isSetupComplete') ?? false),
          builder: (context, setupSnapshot) {
            if (setupSnapshot.connectionState == ConnectionState.waiting) {
              return const BaseScaffold(
                backgroundColor: Color(0xFF0B0616),
                body: DashboardSkeleton(),
              );
            }

            if (setupSnapshot.data == true) {
              // Setup complete, proceed to login
              return const LoginScreen();
            } else {
              // Setup not complete, show onboarding
              return const OnboardingScreen();
            }
          },
        );
      },
    );
  }
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  final List<OnboardingContent> _contents = [
    OnboardingContent(
      title: 'ACCESS GRANTED',
      description: "Step into the world's first Focus-as-a-Game system.",
      lottie: 'assets/lottie/cyber_pulse.json',
    ),
    OnboardingContent(
      title: 'MISSION: PRODUCTIVITY',
      description: "Complete quests, earn XP, and climb the Guild leaderboard.",
      lottie: 'assets/lottie/cyber_pulse.json',
    ),
    OnboardingContent(
      title: 'PROTOCOL ACTIVE',
      description:
          "Remote Focus Lock means zero distractions during deep work sessions.",
      lottie: 'assets/lottie/cyber_pulse.json',
    ),
  ];

  Future<void> _finishOnboarding() async {
    if (!mounted) return;
    
    // All permission requests have been removed from here.
    // They are now handled strictly within the SetupScreen logic.
    
    // Navigate to SetupScreen after Onboarding
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const SetupScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BaseScaffold(
      showAiFab: false,
      backgroundColor: const Color(0xFF0B0616),
      body: Stack(
        children: [
          // Background accents
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.center,
                  radius: 1.2,
                  colors: [
                    const Color(0xFF8B5CF6).withValues(alpha: 0.15),
                    const Color(0xFF0B0616),
                    const Color(0xFF0B0616),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    onPageChanged: (value) {
                      setState(() {
                        _currentPage = value;
                      });
                    },
                    itemCount: _contents.length,
                    itemBuilder: (context, index) {
                      return _buildSlide(_contents[index]);
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: SmoothPageIndicator(
                    controller: _pageController,
                    count: _contents.length,
                    effect: ExpandingDotsEffect(
                      activeDotColor: const Color(0xFF8B5CF6),
                      dotColor: Colors.white24,
                      dotHeight: 8,
                      dotWidth: 8,
                      expansionFactor: 3,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 40),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: _currentPage == _contents.length - 1
                        ? _buildInitButton()
                        : _buildNextButton(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlide(OnboardingContent content) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            height: 300,
            child: Lottie.asset(
              content.lottie,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) {
                return const Center(
                  child: Icon(
                    Icons.hub_rounded,
                    size: 100,
                    color: Color(0xFF8B5CF6),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 48),
          Text(
            content.title,
            textAlign: TextAlign.center,
            style: GoogleFonts.orbitron(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            content.description,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white60,
              fontSize: 16,
              height: 1.5,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNextButton() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        TextButton(
          onPressed: _finishOnboarding,
          child: Text(
            'SKIP PRE-FLIGHT',
            style: GoogleFonts.orbitron(
              color: Colors.white38,
              fontSize: 12,
              letterSpacing: 1.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF8B5CF6).withValues(alpha: 0.2),
            foregroundColor: const Color(0xFF8B5CF6),
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFF8B5CF6), width: 1.5),
            ),
          ),
          onPressed: () {
            _pageController.nextPage(
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeInOut,
            );
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Text(
                'NEXT',
                style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 2),
              ),
              SizedBox(width: 8),
              Icon(Icons.arrow_forward_ios_rounded, size: 16),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInitButton() {
    return Container(
      width: double.infinity,
      height: 60,
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8B5CF6).withValues(alpha: 0.4),
            blurRadius: 20,
            spreadRadius: 2,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF8B5CF6),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: _finishOnboarding,
        child: Text(
          'INITIALIZE SYSTEM',
          style: GoogleFonts.orbitron(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
          ),
        ),
      ),
    );
  }
}

class OnboardingContent {
  final String title;
  final String description;
  final String lottie;

  OnboardingContent({
    required this.title,
    required this.description,
    required this.lottie,
  });
}
