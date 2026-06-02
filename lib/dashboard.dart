import 'dart:async';
import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:quest_lift/focus_screen.dart';
import 'package:quest_lift/location_quest.dart';
import 'package:quest_lift/profile.dart';
import 'package:quest_lift/xp_utils.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import 'add_quest_screen.dart';
import 'rankings_screen.dart';
import 'services/auth_service.dart';
import 'notification_screen.dart';
import 'services/notification_service.dart';
import 'services/alarm_service.dart';
import 'widgets/base_scaffold.dart';
import 'widgets/shimmer_skeleton.dart';
import 'activity_screen.dart';

// ── Category enum ─────────────────────────────────────────────────────────────
enum _QuestCategory { all, goalBased, assigned }

class MainNavigationWrapper extends StatefulWidget {
  final int initialPage;
  const MainNavigationWrapper({super.key, this.initialPage = 0});

  @override
  State<MainNavigationWrapper> createState() => _MainNavigationWrapperState();
}

class _MainNavigationWrapperState extends State<MainNavigationWrapper> {
  late PageController _pageController;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialPage;
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }
  void _onPageChanged(int index) {
    setState(() {
      _currentIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return BaseScaffold(
      showAiFab: _currentIndex == 0,
      backgroundColor: const Color(0xFF0B0616),
      extendBody: true,
      body: PageView(
        controller: _pageController,
        onPageChanged: _onPageChanged,
        physics: const BouncingScrollPhysics(),
        children: [
          DashboardContent(
            key: DashboardContent.globalKey,
            isContent: true,
            onProfileTap: () => _pageController.animateToPage(
              3,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
            ),
          ),
          FocusScreen(isContent: true),
          RankingsScreen(isContent: true),
          ProfileScreen(isContent: true),
        ],
      ),
      bottomNavigationBar: _ImprovedBottomNav(
        currentIndex: _currentIndex,
        onTap: (index) {
          _pageController.animateToPage(
            index,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddQuestScreen()),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: Container(
          width: 60,
          height: 60,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [Color(0xFF8B5CF6), Color(0xFFD946EF)],
            ),
            boxShadow: [
              BoxShadow(
                color: Color(0xFF8B5CF6),
                blurRadius: 15,
                spreadRadius: 2,
              ),
            ],
          ),
          child: const Icon(Icons.add, color: Colors.white, size: 32),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
    );
  }
}

class _ImprovedBottomNav extends StatelessWidget {
  final int currentIndex;
  final Function(int) onTap;

  const _ImprovedBottomNav({required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 85, 
      decoration: BoxDecoration(
        color: const Color(0xFF130D22),
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.05), width: 1),
        ),
      ),
      child: BottomAppBar(
        color: Colors.transparent,
        elevation: 0,
        notchMargin: 12,
        padding: const EdgeInsets.only(bottom: 12),
        shape: const CircularNotchedRectangle(),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _navItem(Icons.map, "MAP", 0),
            _navItem(Icons.lock_clock, "FOCUS", 1),
            const SizedBox(width: 60), // Space for FAB
            _navItem(Icons.emoji_events, "RANK", 2),
            _navItem(Icons.person, "PROFILE", 3),
          ],
        ),
      ),
    );
  }

  Widget _navItem(IconData icon, String label, int index) {
    final bool isSelected = currentIndex == index;

    return Expanded(
      child: InkWell(
        onTap: () => onTap(index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isSelected ? const Color(0xFF8B5CF6) : Colors.white38,
              size: 24,
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: GoogleFonts.orbitron(
                  color: isSelected ? const Color(0xFF8B5CF6) : Colors.white38,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DashboardContent extends StatefulWidget {
  final bool isContent;
  final VoidCallback? onProfileTap;

  /// A GlobalKey that settings (or any other screen) can use to call
  /// [refreshGuildTracking] when the user's guild has changed.
  static final GlobalKey<DashboardContentState> globalKey =
      GlobalKey<DashboardContentState>();

  const DashboardContent({super.key, this.isContent = false, this.onProfileTap});

  @override
  State<DashboardContent> createState() => DashboardContentState();
}

class DashboardContentState extends State<DashboardContent>
    with SingleTickerProviderStateMixin {
  static const bg = Color(0xFF0B0616);
  static const accent = Color(0xFF8B5CF6);

  final AuthService _authService = AuthService();
  Map<String, dynamic>? userData;
  String? photoUrl;
  bool _isLoading = true;

  // Category filter state
  _QuestCategory _selectedCategory = _QuestCategory.all;
  late TabController _tabController;

  // ── Remote lock (global, fires from any screen) ──────────────────────────
  StreamSubscription<DocumentSnapshot>? _remoteLockSub;
  bool _remoteLockHandled = false; // prevents double-firing on re-subscribe

  // Global org blacklist listener (Firestore → background task storage) ──────
  StreamSubscription<DocumentSnapshot>? _blacklistSub;
  final Set<String> _animatingQuests = {};
  final Map<String, String> _animatingQuestTitles = {};

  // Geo-tracing for Guild Presence
  StreamSubscription<Position>? _positionSub;
  Timer? _locationTimer;

  StreamSubscription<QuerySnapshot>? _notificationSub;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(
          () => _selectedCategory = _QuestCategory.values[_tabController.index],
        );
      }
    });
    _fetchUserData();
    _listenRemoteLock();
    _listenForPendingQuests();
    _rescheduleAlarms();
  }

  /// Called by SettingsScreen after the user changes their guild.
  /// Re-fetches the user profile and reinitialises the location stream
  /// so the presence indicator and rankings query use the new guild.
  Future<void> refreshGuildTracking() async {
    // Cancel old subscriptions before starting fresh ones.
    _positionSub?.cancel();
    _locationTimer?.cancel();
    _blacklistSub?.cancel();

    // Re-fetch the full user doc so userData reflects the new guildName.
    await _fetchUserData();
    // _fetchUserData already calls _listenGlobalBlacklist() and _listenLocation().
  }

  Future<void> _rescheduleAlarms() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('quests')
          .where('status', isEqualTo: 'active')
          .get();
          
      for (var doc in snapshot.docs) {
        final data = doc.data();
        if (data['deadline'] != null) {
          final deadline = (data['deadline'] as Timestamp).toDate();
          final title = data['title'] ?? 'Mission';
          final int reminderMinutes = data['reminderMinutes'] as int? ?? 10;
          await AlarmService.scheduleQuestAlarm(doc.id.hashCode, deadline, title, reminderMinutes: reminderMinutes);
        }
      }
    } catch (e) {
      debugPrint('Error rescheduling alarms: $e');
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _remoteLockSub?.cancel();
    _blacklistSub?.cancel();
    _positionSub?.cancel();
    _locationTimer?.cancel();
    _notificationSub?.cancel();
    super.dispose();
  }

  void _listenForPendingQuests() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final query = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('quests')
        .where('status', isEqualTo: 'active');

    // Time to ignore old tasks (only fetch ones created recently)
    final ignoreBefore = DateTime.now().subtract(const Duration(minutes: 1));

    _notificationSub = query.snapshots().listen((snap) {
      for (final change in snap.docChanges) {
        if (change.type == DocumentChangeType.added) {
          final data = change.doc.data();
          if (data != null && data['createdAt'] != null) {
            final createdAt = (data['createdAt'] as Timestamp).toDate();
            if (createdAt.isAfter(ignoreBefore)) {
              NotificationService.showNotification(
                id: change.doc.id.hashCode,
                title: 'New Mission Assigned! 🚀',
                body: data['title'] ?? 'Check your pending quests.',
              );
            }
          }
        }
      }
    });
  }

  // ── Global Remote Lock Listener ──────────────────────────────────────────
  /// Watches isRemoteLocked on the student's Firestore doc.
  /// Fires even when the student has never opened FocusScreen.
  void _listenRemoteLock() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    _remoteLockSub = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .snapshots()
        .listen((snap) async {
          if (!snap.exists || !mounted) return;
          final data = snap.data() ?? {};
          final locked = data['isRemoteLocked'] as bool? ?? false;
          final meetingMode = data['meetingModeActive'] as bool? ?? false;

          final shouldLock = locked || meetingMode;

          if (shouldLock && !_remoteLockHandled) {
            _remoteLockHandled = true;

            final msg = meetingMode
                ? 'MEETING MODE ACTIVE: Focus Protocol enforced.'
                : 'Remote Focus Protocol activated by admin.';

            // Show a heads-up banner
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    Icon(
                      meetingMode ? Icons.groups_3_rounded : Icons.lock_rounded,
                      color: const Color(0xFFFF4C6A),
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        msg,
                        style: const TextStyle(
                          color: Color(0xFFFF4C6A),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                backgroundColor: const Color(0xFF1A1230),
                duration: const Duration(seconds: 3),
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                margin: const EdgeInsets.all(16),
              ),
            );

            // Small delay so the snackbar is visible before navigating
            await Future.delayed(const Duration(milliseconds: 800));
            if (!mounted) return;

            // Navigate to FocusScreen from wherever the student is
            Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const FocusScreen()));
          } else if (!shouldLock) {
            // Admin released the lock — reset flag so a future lock works again
            _remoteLockHandled = false;
          }
        });
  }

  // ── Global Blacklist Listener (Firestore → FlutterForegroundTask storage) ──
  /// Watches organizations/{orgName}/config/appControl.
  /// When the admin updates the blacklist, this fires on EVERY member's device
  /// and writes the list to FlutterForegroundTask storage so the background
  /// isolate picks it up on its next 1.5 s cycle.
  void _listenGlobalBlacklist() {
    // We need the orgName — wait until userData is loaded.
    // Re-called after _fetchUserData sets userData.
    final orgName = userData?['orgName'] as String?;
    if (orgName == null || orgName.isEmpty) return;

    _blacklistSub?.cancel();
    _blacklistSub = FirebaseFirestore.instance
        .collection('organizations')
        .doc(orgName)
        .collection('config')
        .doc('activeBlocklist')
        .snapshots()
        .listen((snap) async {
          if (!snap.exists) return;
          final list = (snap.data()?['packages'] as List<dynamic>? ?? [])
              .cast<String>();
          await FlutterForegroundTask.saveData(
            key: 'globalBlockedApps',
            value: list.join(','),
          );
        });
  }

  // ── Geo-tracing Presence Logic ───────────────────────────────────────────
  Future<void> _listenLocation() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    if (permission == LocationPermission.deniedForever) return;

    final orgName = userData?['guildName'] ?? userData?['orgName'];
    
    // reset status if no guild is assigned
    if (orgName == null || orgName.isEmpty || orgName == 'Self' || orgName == 'UNASSIGNED') {
      if (userData?['isAtGuild'] == true && mounted) {
        setState(() {
          userData ??= {};
          userData!['isAtGuild'] = false;
        });
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .update({'isAtGuild': false});
      }
      return;
    }

    final guildDoc = await FirebaseFirestore.instance.collection('guilds').doc(orgName).get();
    if (!guildDoc.exists) return;

    final guildData = guildDoc.data()!;
    final double? guildLat = (guildData['geoLat'] as num?)?.toDouble();
    final double? guildLng = (guildData['geoLng'] as num?)?.toDouble();
    final double radiusLimit = (guildData['geoRadius'] as num?)?.toDouble() ?? 300.0;

    if (guildLat == null || guildLng == null) {
      if (userData?['isAtGuild'] == true && mounted) {
        setState(() {
          userData ??= {};
          userData!['isAtGuild'] = false;
        });
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .update({'isAtGuild': false});
      }
      return;
    }

    void updatePresence(Position position) async {
      final distance = Geolocator.distanceBetween(
        position.latitude,
        position.longitude,
        guildLat,
        guildLng,
      );

      final isAtGuild = distance <= radiusLimit;
      final currentIsAtGuild = userData?['isAtGuild'] as bool? ?? false;

      if (currentIsAtGuild != isAtGuild && mounted) {
        setState(() {
          userData ??= {};
          userData!['isAtGuild'] = isAtGuild;
        });
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .update({'isAtGuild': isAtGuild});
      }
    }

    // Initial immediate check to avoid stale display
    try {
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null) updatePresence(lastKnown);
      
      final initialPosition = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
        timeLimit: const Duration(seconds: 10),
      );
      updatePresence(initialPosition);
    } catch (e) {
      debugPrint('Initial location check failed: $e');
    }

    _positionSub?.cancel();
    _positionSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        timeLimit: Duration(minutes: 5),
      ),
    ).listen(
      (Position position) {
        updatePresence(position);
      },
      onError: (e) => debugPrint('Location stream error: $e'),
    );

    _locationTimer?.cancel();
    _locationTimer = Timer.periodic(const Duration(seconds: 20), (timer) async {
      if (!mounted) {
        timer.cancel();
        return;
      }
      try {
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 8),
        );
        updatePresence(position);
      } catch (e) {
        debugPrint('Location periodic check failed: $e');
      }
    });
  }

  Future<void> _deleteQuest(
    String questId, {
    bool isSystemGenerated = false,
    bool isGlobal = false,
  }) async {
    if (isGlobal) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "🛡 Admin Protocol: Assigned quests cannot be removed.",
          ),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }

    // Confirmation dialog
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1230),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          "DELETE MISSION?",
          style: GoogleFonts.orbitron(
            color: Colors.redAccent,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: const Text(
          "Are you sure you want to scrub this mission from your log?",
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              "CANCEL",
              style: TextStyle(color: Colors.white38),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              "DELETE",
              style: TextStyle(
                color: Colors.redAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('quests')
        .doc(questId)
        .delete();

    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Quest Deleted")));
    }
  }

  Future<void> _fetchUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    final prefs = await SharedPreferences.getInstance();

    if (mounted) {
      final cachedXp = prefs.getInt('cached_user_xp');
      final cachedLevel = prefs.getInt('cached_user_level');
      final cachedGuildName = prefs.getString('cached_user_guildName');
      final cachedPhotoUrl = prefs.getString('cached_user_photoUrl');

      if (cachedXp != null || cachedLevel != null || cachedGuildName != null || cachedPhotoUrl != null) {
        setState(() {
          userData ??= {};
          if (cachedXp != null) userData!['xp'] = cachedXp;
          if (cachedLevel != null) userData!['level'] = cachedLevel;
          if (cachedGuildName != null) {
            if (userData!['guildName'] != null) {
              userData!['guildName'] = cachedGuildName;
            } else if (userData!['orgName'] != null) {
              userData!['orgName'] = cachedGuildName;
            } else {
              userData!['guildName'] = cachedGuildName;
            }
          }
          if (cachedPhotoUrl != null) photoUrl = cachedPhotoUrl;
          _isLoading = false;
        });
      }
    }

    final userDoc = await _authService.getUserData();
    if (mounted) {
      setState(() {
        if (userDoc != null && userDoc.exists) {
          userData = userDoc.data() as Map<String, dynamic>?;
          if (userData != null) {
            prefs.setInt('cached_user_xp', (userData!['xp'] as num?)?.toInt() ?? 0);
            final level = (userData!['level'] as num?)?.toInt() ?? 
                          XpUtils.currentLevel((userData!['xp'] as num?)?.toInt() ?? 0);
            prefs.setInt('cached_user_level', level);
            final guildName = userData!['guildName'] ?? userData!['orgName'];
            if (guildName != null) prefs.setString('cached_user_guildName', guildName);
          }
        }
        photoUrl = user.photoURL;
        if (photoUrl != null) {
          prefs.setString('cached_user_photoUrl', photoUrl!);
        }
        _isLoading = false;
      });
      // Now that we have userData (including orgName), we can start the listener.
      _listenGlobalBlacklist();
      _listenLocation();
    }
  }

  Color _getRankColor() {
    final int xp = (userData?['xp'] as num?)?.toInt() ?? 0;
    final int level = XpUtils.currentLevel(xp);
    if (level < 10) return const Color(0xFFCD7F32);
    if (level < 25) return const Color(0xFFC0C0C0);
    return const Color(0xFFFFD700);
  }

  Widget _glassCard({required Widget child}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1230),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
          ),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = SafeArea(
      child: _isLoading
          ? const DashboardSkeleton()
          : RefreshIndicator(
              onRefresh: _fetchUserData,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _topBar(),
                    const SizedBox(height: 28),
                    _statsCard(),
                    const SizedBox(height: 30),
                    _activeDeployments(),
                    const SizedBox(height: 30),
                    _rankSection(),
                    const SizedBox(height: 120),
                  ],
                ),
              ),
            ),
    );

    if (widget.isContent) return content;

    return BaseScaffold(
      backgroundColor: bg,
      body: content,
    );
  }

  // ── Top bar ──────────────────────────────────────────────────────────────

  Widget _topBar() {
    final bool isAtGuild = userData?['isAtGuild'] as bool? ?? false;
    final String orgName =
        userData?['guildName'] ?? userData?['orgName'] ?? 'Unknown Guild';
    final String statusText = isAtGuild
        ? 'AT GUILD: ${orgName.toUpperCase()}'
        : (orgName == 'Self' || orgName == 'UNASSIGNED'
            ? 'NAVIGATING TO MISSION SITE...'
            : 'NOT AT GUILD');
    final Color statusColor = isAtGuild
        ? Colors.greenAccent
        : (orgName == 'Self' || orgName == 'UNASSIGNED'
            ? Colors.amberAccent
            : Colors.redAccent);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        GestureDetector(
          onTap: () {
            if (widget.onProfileTap != null) {
              widget.onProfileTap!();
            } else {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              );
            }
          },
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(seconds: 2),
            builder: (context, value, child) {
              return Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: _getRankColor().withValues(alpha: 0.5 * value),
                      blurRadius: 15,
                      spreadRadius: 2,
                    ),
                  ],
                  border: Border.all(color: _getRankColor(), width: 2),
                ),
                child: CircleAvatar(
                  radius: 20,
                  backgroundImage: photoUrl != null
                      ? CachedNetworkImageProvider(photoUrl!)
                      : null,
                  child: photoUrl == null
                      ? const Icon(Icons.person, color: Colors.white, size: 20)
                      : null,
                ),
              );
            },
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: .15),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: statusColor.withValues(alpha: .5)),
                  ),
                  child: Text(
                    statusText,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: GoogleFonts.orbitron(
                      color: statusColor,
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.5,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "QuestLift",
                  style: GoogleFonts.orbitron(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
        Row(
          children: [
            GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ActivityScreen()),
                );
              },
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFF1A1230),
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                child: const Icon(Icons.calendar_month_rounded, 
                    color: Colors.white54, size: 18),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const NotificationScreen()),
                );
              },
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFF1A1230),
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                child: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseAuth.instance.currentUser != null
                      ? FirebaseFirestore.instance
                            .collection('users')
                            .doc(FirebaseAuth.instance.currentUser!.uid)
                            .collection('quests')
                            .where('status', isEqualTo: 'active')
                            .snapshots()
                      : null,
                  builder: (context, snapshot) {
                    final int pendingCount = snapshot.data?.docs.length ?? 0;
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        const Icon(Icons.notifications, color: Colors.white54, size: 18),
                        if (pendingCount > 0)
                          Positioned(
                            right: 8,
                            top: 8,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: Colors.redAccent,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Stats card ───────────────────────────────────────────────────────────

  Widget _statsCard() {
    final int xp = (userData?['xp'] as num?)?.toInt() ?? 0;
    final int level = XpUtils.currentLevel(xp);
    final int xpInLevel = XpUtils.xpInCurrentLevel(xp);
    final int xpNeeded = XpUtils.xpNeededForCurrentLevel(xp);
    final int xpToNext = xpNeeded - xpInLevel;

    return _glassCard(
      child: Column(
        children: [
          _progress("VITALITY", 75, 100, Colors.red, Colors.redAccent),
          const SizedBox(height: 22),
          _progress(
            "EXPERIENCE (Lv $level)",
            xpInLevel,
            xpNeeded,
            accent,
            const Color(0xFFD946EF),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              "Level ${level + 1} unlocks: ${level + 1 >= 10 ? 'Elite Rank' : 'New Avatar Border'} ($xpToNext XP remaining)",
              style: GoogleFonts.orbitron(
                color: accent,
                fontSize: 9,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _progress(String title, int value, int max, Color start, Color end) {
    final percent = (max > 0) ? (value / max).clamp(0.0, 1.0) : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(
                  title.startsWith("VITALITY")
                      ? Icons.favorite
                      : Icons.flash_on,
                  color: start,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: GoogleFonts.orbitron(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            Text("$value/$max", style: const TextStyle(color: Colors.white54)),
          ],
        ),
        const SizedBox(height: 10),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: percent),
          duration: const Duration(seconds: 1),
          curve: Curves.easeOutCubic,
          builder: (context, val, child) {
            return Container(
              height: 12,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: Colors.white12,
                boxShadow: [
                  BoxShadow(
                    color: val > 0
                        ? start.withValues(alpha: 0.5)
                        : Colors.transparent,
                    blurRadius: 10,
                    spreadRadius: 1,
                  ),
                ],
              ),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: val,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: LinearGradient(colors: [start, end]),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  // ── Rank section ─────────────────────────────────────────────────────────

  Widget _rankSection() {
    final int xp = (userData?['xp'] as num?)?.toInt() ?? 0;
    final int level =
        (userData?['level'] as num?)?.toInt() ?? XpUtils.currentLevel(xp);
    final playerClass =
        userData?['playerClass']?.toString().toUpperCase() ?? 'WANDERER';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.military_tech, color: _getRankColor(), size: 16),
              const SizedBox(width: 6),
              Text(
                "RANK ${playerClass[0]}$level",
                style: GoogleFonts.orbitron(
                  color: accent,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          "Level $level $playerClass",
          style: GoogleFonts.orbitron(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 16),
        _glassCard(
          child: Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: Colors.orangeAccent,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  "Rival Tracker: Player 'ShadowNinja' is 50 XP ahead in State Rankings",
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 13,
                  ),
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios,
                color: Colors.white54,
                size: 14,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Active Deployments with Category Tabs ────────────────────────────────

  Widget _activeDeployments() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Section header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              "ACTIVE DEPLOYMENTS",
              style: GoogleFonts.orbitron(
                color: accent.withValues(alpha: 0.7),
                fontSize: 10,
                letterSpacing: 2,
                fontWeight: FontWeight.bold,
              ),
            ),
            StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .doc(user.uid)
                  .collection('quests')
                  .where('status', isEqualTo: 'active')
                  .snapshots(),
              builder: (_, snap) => Text(
                "${snap.data?.docs.length ?? 0} PENDING",
                style: GoogleFonts.orbitron(
                  color: accent,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // ── Category Tab Bar
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1A1230),
            borderRadius: BorderRadius.circular(30),
          ),
          child: TabBar(
            controller: _tabController,
            indicatorSize: TabBarIndicatorSize.tab,
            indicator: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF8B5CF6), Color(0xFFD946EF)],
              ),
              borderRadius: BorderRadius.circular(30),
            ),
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white38,
            labelStyle: GoogleFonts.orbitron(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
            dividerColor: Colors.transparent,
            tabs: const [
              Tab(text: "ALL"),
              Tab(text: "GOALS"),
              Tab(text: "GUILD"),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // ── Quest list filtered by category
        StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .collection('quests')
              .where('status', isEqualTo: 'active')
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Column(
                children: List.generate(3, (index) => const SecurityProtocolSkeleton()),
              );
            }
            if (snapshot.hasError) {
              return Center(
                child: Text(
                  "Error: ${snapshot.error}",
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              );
            }

            var docs = snapshot.data?.docs ?? [];

            // In-memory sort: goal-based ascending, others newest first
            docs.sort((a, b) {
              final aData = a.data() as Map<String, dynamic>;
              final bData = b.data() as Map<String, dynamic>;

              if (_selectedCategory == _QuestCategory.goalBased) {
                final aSched = aData['scheduled_date'] as Timestamp?;
                final bSched = bData['scheduled_date'] as Timestamp?;
                if (aSched != null && bSched != null) {
                  return aSched.compareTo(bSched);
                }
                return (aData['title'] as String? ?? '').compareTo(
                  bData['title'] as String? ?? '',
                );
              } else {
                final aTime = aData['createdAt'] as Timestamp?;
                final bTime = bData['createdAt'] as Timestamp?;
                if (aTime == null && bTime == null) return 0;
                if (aTime == null) return 1;
                if (bTime == null) return -1;
                return bTime.compareTo(aTime);
              }
            });

            // ── Track animating quests that are no longer in Firestore snapshot (Task 1)
            final activeDocIds = docs.map((d) => d.id).toSet();
            final finishedButAnimatingIds = _animatingQuests.where((id) => !activeDocIds.contains(id)).toList();

            // ── Category filter
            docs = docs.where((doc) {
              final quest = doc.data() as Map<String, dynamic>;
              final isSystemGenerated = quest['isSystemGenerated'] == true;
              final isGlobal = quest['isGlobal'] == true;
              final hasAimGroup =
                  (quest['aimGroup'] as String? ?? '').isNotEmpty;

              switch (_selectedCategory) {
                case _QuestCategory.all:
                  // All pending quests
                  return true;
                case _QuestCategory.goalBased:
                  // Goal-Based = AI-generated from an Aim roadmap
                  return isSystemGenerated && hasAimGroup;
                case _QuestCategory.assigned:
                  // Assigned = admin-deployed global quests
                  return isGlobal ||
                      (isSystemGenerated &&
                          !hasAimGroup &&
                          (quest['videoUrl'] as String? ?? '').isEmpty);
              }
            }).toList();

            if (docs.isEmpty) {
              final emptyMsgs = {
                _QuestCategory.all:
                    "NO ACTIVE MISSIONS\nAdd a new quest to get started!",
                _QuestCategory.goalBased:
                    "NO GOAL-BASED QUESTS\nChat with Quest Master to generate an Aim roadmap!",
                _QuestCategory.assigned:
                    "NO ASSIGNED QUESTS\nYour admin hasn't deployed any quests yet.",
              };
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Column(
                    children: [
                      Icon(
                        Icons.inbox_outlined,
                        color: accent.withValues(alpha: 0.3),
                        size: 48,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        emptyMsgs[_selectedCategory] ?? "NO ACTIVE MISSIONS",
                        textAlign: TextAlign.center,
                        style: GoogleFonts.orbitron(
                          color: Colors.white24,
                          fontSize: 10,
                          height: 1.6,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            return ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: docs.length + finishedButAnimatingIds.length,
              itemBuilder: (context, index) {
                if (index < finishedButAnimatingIds.length) {
                  final id = finishedButAnimatingIds[index];
                  return _QuestSuccessAnimation(title: _animatingQuestTitles[id] ?? "Mission Complete");
                }
                
                final docIndex = index - finishedButAnimatingIds.length;
                final quest = docs[docIndex].data() as Map<String, dynamic>;
                final questId = docs[docIndex].id;

                final questTitle = quest['title'] ?? 'Unnamed Mission';
                final questType = quest['type'] as String? ?? 'GENERAL';
                final durationMinutes =
                    (quest['durationMinutes'] as num?)?.toInt() ?? 25;
                final xpReward = (quest['xp'] as num?)?.toInt() ?? 0;
                final isGeoLinked = quest['isGeoLinked'] == true;
                final geoLat = (quest['geoLat'] as num?)?.toDouble();
                final geoLng = (quest['geoLng'] as num?)?.toDouble();
                final leetcodeUrl = quest['leetcodeUrl'] as String?;
                final leetcodeDifficulty =
                    quest['leetcodeDifficulty'] as String?;
                final videoUrl = quest['videoUrl'] as String?;
                final isSystemGenerated = quest['isSystemGenerated'] == true;
                final aimGroup = quest['aimGroup'] as String?;
                final description =
                    quest['objective'] as String? ?? 'No intel provided.';

                if (_animatingQuests.contains(questId)) {
                  return _QuestSuccessAnimation(title: questTitle);
                }

                return Padding(
                  padding: const EdgeInsets.only(bottom: 16.0),
                  child: _deploymentCard(
                    questId: questId,
                    title: questTitle,
                    subtitle: description,
                    xpLabel: '+$xpReward XP',
                    questType: questType,
                    durationMinutes: durationMinutes,
                    xpReward: xpReward,
                    isGeoLinked: isGeoLinked,
                    geoLat: geoLat,
                    geoLng: geoLng,
                    leetcodeUrl: leetcodeUrl,
                    leetcodeDifficulty: leetcodeDifficulty,
                    isSystemGenerated: isSystemGenerated,
                    videoUrl: videoUrl,
                    aimGroup: aimGroup,
                    fullQuest: quest,
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  IconData _getIconForQuestType(String? type) {
    switch (type) {
      case 'FOCUS':
        return Icons.center_focus_strong;
      case 'MOVEMENT':
        return Icons.directions_run;
      case 'STUDY':
        return Icons.book;
      case 'REST':
        return Icons.hotel;
      case 'LEETCODE':
        return Icons.code;
      case 'SELF':
        return Icons.person_outline;
      default:
        return Icons.help_outline;
    }
  }

  // ── Deployment Card (compact clickable) ──────────────────────────────────

  Widget _deploymentCard({
    required String questId,
    required String title,
    required String subtitle,
    required String xpLabel,
    required String questType,
    required int durationMinutes,
    required int xpReward,
    required bool isGeoLinked,
    double? geoLat,
    double? geoLng,
    String? leetcodeUrl,
    String? leetcodeDifficulty,
    bool isSystemGenerated = false,
    String? videoUrl,
    String? aimGroup,
    required Map<String, dynamic> fullQuest,
  }) {
    return GestureDetector(
      onTap: () => _showQuestOverlay(
        questId: questId,
        title: title,
        subtitle: subtitle,
        questType: questType,
        durationMinutes: durationMinutes,
        xpReward: xpReward,
        isGeoLinked: isGeoLinked,
        geoLat: geoLat,
        geoLng: geoLng,
        leetcodeUrl: leetcodeUrl,
        isSystemGenerated: isSystemGenerated,
        videoUrl: videoUrl,
        aimGroup: aimGroup,
      ),
      child: _glassCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            /// TOP ROW
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .15),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(_getIconForQuestType(questType), color: accent),
                ),

                const SizedBox(width: 14),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.orbitron(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(color: Colors.white38),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ],
                  ),
                ),

                /// EDIT BUTTON
                if (fullQuest['isGlobal'] != true)
                  IconButton(
                    icon: const Icon(Icons.edit, color: Colors.orange),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AddQuestScreen(editQuestId: questId),
                        ),
                      );
                    },
                  ),

                /// DELETE BUTTON
                if (fullQuest['isGlobal'] != true)
                  IconButton(
                    icon: Icon(
                      Icons.delete,
                      color: isSystemGenerated ? Colors.grey : Colors.red,
                    ),
                    onPressed: () => _deleteQuest(
                      questId,
                      isSystemGenerated: isSystemGenerated,
                      isGlobal: fullQuest['isGlobal'] == true,
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 14),

            /// TAGS ROW
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _tag(xpLabel, accent),
                      _tag(questType, Colors.greenAccent),
                      if (questType == "FOCUS" || questType == "STUDY")
                        _tag("$durationMinutes MIN", Colors.cyanAccent),
                      if (isGeoLinked) _tag("Geo Linked", Colors.blueAccent),
                      if (videoUrl != null && videoUrl.isNotEmpty)
                        _tag("📺 Study Video", Colors.redAccent),
                      if (isSystemGenerated)
                        _tag(
                          fullQuest['isGlobal'] == true
                              ? '🛡 Assigned'
                              : 'AI Quest',
                          fullQuest['isGlobal'] == true
                              ? const Color(0xFF059669)
                              : const Color(0xFFD946EF),
                        ),
                      if (fullQuest['isGlobal'] == true &&
                          fullQuest['assignedByName'] != null)
                        _tag(
                          '👤 Assigned by: ${fullQuest['assignedByName']}',
                          const Color(0xFF059669),
                        ),
                    ],
                  ),
                ),
                // Tap hint
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: Icon(Icons.touch_app, color: Colors.white24, size: 16),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── Glassmorphism Quest Detail Overlay ───────────────────────────────────

  void _showQuestOverlay({
    required String questId,
    required String title,
    required String subtitle,
    required String questType,
    required int durationMinutes,
    required int xpReward,
    required bool isGeoLinked,
    double? geoLat,
    double? geoLng,
    String? leetcodeUrl,
    bool isSystemGenerated = false,
    String? videoUrl,
    String? aimGroup,
  }) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Quest Detail',
      barrierColor: Colors.black.withValues(alpha: 0.75),
      transitionDuration: const Duration(milliseconds: 300),
      transitionBuilder: (_, anim, __, child) {
        return ScaleTransition(
          scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
          child: FadeTransition(opacity: anim, child: child),
        );
      },
      pageBuilder: (ctx, _, __) {
        return _QuestDetailOverlay(
          questId: questId,
          title: title,
          description: subtitle,
          questType: questType,
          durationMinutes: durationMinutes,
          xpReward: xpReward,
          isGeoLinked: isGeoLinked,
          geoLat: geoLat,
          geoLng: geoLng,
          leetcodeUrl: leetcodeUrl,
          isSystemGenerated: isSystemGenerated,
          videoUrl: videoUrl,
          aimGroup: aimGroup,
          onStart: () {
            Navigator.pop(ctx);
            _handleStartQuest(
              questId: questId,
              questTitle: title,
              questType: questType,
              durationMinutes: durationMinutes,
              xpReward: xpReward,
              geoLat: geoLat,
              geoLng: geoLng,
              leetcodeUrl: leetcodeUrl,
              videoUrl: videoUrl,
            );
          },
        );
      },
    );
  }

  // ── Start quest router ──────────────────────────────────────────────────

  Future<void> _handleStartQuest({
    required String questId,
    required String questTitle,
    required String questType,
    required int durationMinutes,
    required int xpReward,
    double? geoLat,
    double? geoLng,
    String? leetcodeUrl,
    String? videoUrl,
  }) async {
    bool? completed;

    switch (questType) {
      case 'FOCUS':
      case 'STUDY':
        completed = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => FocusScreen(
              initialMinutes: durationMinutes,
              autoStart: true,
              questId: questId,
              questTitle: questTitle,
              questType: questType,
              xpReward: xpReward,
              videoUrl: videoUrl,
            ),
          ),
        );
        break;

      case 'MOVEMENT':
        completed = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => QuestLogScreen(
              questId: questId,
              questTitle: questTitle,
              xpReward: xpReward,
              targetLat: geoLat ?? 22.7196,
              targetLng: geoLng ?? 75.8577,
            ),
          ),
        );
        break;

      case 'LEETCODE':
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              leetcodeUrl != null
                  ? '🔗 Open in browser: $leetcodeUrl'
                  : '💡 Open LeetCode and solve this problem to earn XP!',
            ),
            backgroundColor: const Color(0xFFF97316),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            margin: const EdgeInsets.all(16),
          ),
        );
        break;

      default:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Starting $questType quest — keep going, Operator!"),
            backgroundColor: accent,
            behavior: SnackBarBehavior.floating,
          ),
        );
        break;
    }

    if (completed == true) {
      _triggerSuccessAnimation(questId, questTitle);
    }
  }

  void _triggerSuccessAnimation(String questId, String title) {
    if (!mounted) return;
    setState(() {
      _animatingQuests.add(questId);
      _animatingQuestTitles[questId] = title;
    });

    Future.delayed(const Duration(milliseconds: 2500), () {
      if (mounted) {
        setState(() {
          _animatingQuests.remove(questId);
          _animatingQuestTitles.remove(questId);
        });
      }
    });
  }

  Widget _tag(String text, Color? color) {
    // Override color logic for quest types if needed
    Color tagColor = color ?? accent;
    if (text == 'SELF') tagColor = const Color(0xFFFFD700);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: tagColor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text.toUpperCase(),
        style: GoogleFonts.orbitron(
          color: tagColor,
          fontSize: 8,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  GLASSMORPHISM QUEST DETAIL OVERLAY
// ══════════════════════════════════════════════════════════════════════════════

class _QuestDetailOverlay extends StatelessWidget {
  final String questId;
  final String title;
  final String description;
  final String questType;
  final int durationMinutes;
  final int xpReward;
  final bool isGeoLinked;
  final double? geoLat;
  final double? geoLng;
  final String? leetcodeUrl;
  final bool isSystemGenerated;
  final String? videoUrl;
  final String? aimGroup;
  final VoidCallback onStart;

  const _QuestDetailOverlay({
    required this.questId,
    required this.title,
    required this.description,
    required this.questType,
    required this.durationMinutes,
    required this.xpReward,
    required this.isGeoLinked,
    this.geoLat,
    this.geoLng,
    this.leetcodeUrl,
    this.isSystemGenerated = false,
    this.videoUrl,
    this.aimGroup,
    required this.onStart,
  });

  static const _accent = Color(0xFF8B5CF6);
  static const _pink = Color(0xFFD946EF);

  Color _typeColor(String type) {
    switch (type) {
      case 'FOCUS':
        return Colors.cyanAccent;
      case 'MOVEMENT':
        return Colors.greenAccent;
      case 'STUDY':
        return Colors.amberAccent;
      case 'LEETCODE':
        return const Color(0xFFF97316);
      case 'REST':
        return Colors.blueAccent;
      default:
        return Colors.white54;
    }
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'FOCUS':
        return Icons.center_focus_strong;
      case 'MOVEMENT':
        return Icons.directions_run;
      case 'STUDY':
        return Icons.book;
      case 'LEETCODE':
        return Icons.code;
      case 'REST':
        return Icons.hotel;
      default:
        return Icons.help_outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tc = _typeColor(questType);

    return Material(
      color: Colors.transparent,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.82,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F001E).withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(
                    color: _accent.withValues(alpha: 0.4),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _accent.withValues(alpha: 0.2),
                      blurRadius: 40,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // ── Header ─────────────────────────────────────────
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  tc.withValues(alpha: 0.3),
                                  _accent.withValues(alpha: 0.2),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: tc.withValues(alpha: 0.5)),
                            ),
                            child: Icon(
                              _typeIcon(questType),
                              color: tc,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  questType,
                                  style: GoogleFonts.orbitron(
                                    color: tc,
                                    fontSize: 10,
                                    letterSpacing: 2,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  title,
                                  style: GoogleFonts.orbitron(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.close,
                              color: Colors.white38,
                            ),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // ── Gradient divider
                      Container(
                        height: 1,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.transparent,
                              _accent.withValues(alpha: 0.6),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 20),

                      // ── Description
                      _detailSection(
                        icon: Icons.description_outlined,
                        label: "MISSION BRIEFING",
                        content: description.isEmpty
                            ? "No additional intel provided."
                            : description,
                      ),

                      const SizedBox(height: 18),

                      // ── Aim group (for AI quests)
                      if (aimGroup != null && aimGroup!.isNotEmpty) ...[
                        _detailSection(
                          icon: Icons.flag_outlined,
                          label: "MASTER AIM",
                          content: aimGroup!,
                          contentColor: _pink,
                        ),
                        const SizedBox(height: 18),
                      ],

                      // ── Rewards grid
                      _sectionLabel("COMBAT REWARDS"),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _rewardChip(
                            Icons.flash_on,
                            "+$xpReward XP",
                            const Color(0xFF22C55E),
                          ),
                          const SizedBox(width: 10),
                          _rewardChip(
                            Icons.timer_outlined,
                            "$durationMinutes MIN",
                            Colors.cyanAccent,
                          ),
                          if (isGeoLinked) ...[
                            const SizedBox(width: 10),
                            _rewardChip(
                              Icons.location_on,
                              "GEO",
                              Colors.blueAccent,
                            ),
                          ],
                        ],
                      ),

                      const SizedBox(height: 20),

                      // ── Requirements
                      _sectionLabel("REQUIREMENTS"),
                      const SizedBox(height: 10),
                      _requirementRow(
                        questType == 'FOCUS' || questType == 'STUDY'
                            ? "App blocking active during session"
                            : questType == 'MOVEMENT'
                            ? "GPS location tracking required"
                            : "Complete the assigned task",
                        icon: Icons.lock_outline,
                      ),
                      if (leetcodeUrl != null) ...[
                        const SizedBox(height: 8),
                        _requirementRow(
                          "LeetCode: ${leetcodeUrl!.length > 40 ? '${leetcodeUrl!.substring(0, 40)}…' : leetcodeUrl!}",
                          icon: Icons.link,
                        ),
                      ],
                      if (isSystemGenerated) ...[
                        const SizedBox(height: 8),
                        _requirementRow(
                          "AI-generated mission — part of your Aim roadmap",
                          icon: Icons.psychology,
                          color: _pink,
                        ),
                      ],

                      if (videoUrl != null && videoUrl!.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        _sectionLabel("STUDY RESOURCE"),
                        const SizedBox(height: 10),
                        _buildCompactVideoChip(videoUrl!),
                      ],

                      const SizedBox(height: 28),

                      // ── Primary CTA
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF8B5CF6), Color(0xFF3B82F6)],
                            ),
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: [
                              BoxShadow(
                                color: _accent.withValues(alpha: 0.5),
                                blurRadius: 20,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                            onPressed: onStart,
                            icon: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                            label: Text(
                              "START ${questType.toUpperCase()} QUEST",
                              style: GoogleFonts.orbitron(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _detailSection({
    required IconData icon,
    required String label,
    required String content,
    Color contentColor = Colors.white70,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel(label, icon: icon),
        const SizedBox(height: 8),
        Text(
          content,
          style: TextStyle(
            color: contentColor,
            fontSize: 14,
            height: 1.6,
            fontStyle: content == "No additional intel provided."
                ? FontStyle.italic
                : FontStyle.normal,
          ),
        ),
      ],
    );
  }

  Widget _sectionLabel(String label, {IconData? icon}) {
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, color: Colors.white38, size: 14),
          const SizedBox(width: 6),
        ],
        Text(
          label,
          style: const TextStyle(
            color: Colors.white38,
            fontSize: 10,
            letterSpacing: 2,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _rewardChip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.orbitron(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _requirementRow(
    String label, {
    IconData icon = Icons.check_circle_outline,
    Color? color,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color ?? Colors.white38, size: 16),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: color ?? Colors.white54,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCompactVideoChip(String url) {
    final videoId = YoutubePlayer.convertUrlToId(url);
    return GestureDetector(
      onTap: () {
        // show a small preview dialog
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.red.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.play_circle_fill,
                color: Colors.red,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "YouTube Study Video",
                    style: GoogleFonts.orbitron(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                  Text(
                    videoId != null ? "ID: $videoId" : url,
                    style: const TextStyle(color: Colors.white38, fontSize: 10),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const Icon(Icons.open_in_new, color: Colors.white38, size: 16),
          ],
        ),
      ),
    );
  }
}

class _QuestSuccessAnimation extends StatefulWidget {
  final String title;
  const _QuestSuccessAnimation({required this.title});

  @override
  State<_QuestSuccessAnimation> createState() => _QuestSuccessAnimationState();
}

class _QuestSuccessAnimationState extends State<_QuestSuccessAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _slideAnim;
  late Animation<double> _scaleAnim;
  late Animation<double> _fadeAnim;

  int _stage = 0; // 0: Tick, 1: Text, 2: Swipe

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );

    _fadeAnim = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _controller, curve: const Interval(0.0, 0.2)),
    );

    _scaleAnim = Tween<double>(begin: 0.5, end: 1.1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.2, 0.5, curve: Curves.elasticOut),
      ),
    );

    _slideAnim = Tween<Offset>(begin: Offset.zero, end: const Offset(1.5, 0))
        .animate(
          CurvedAnimation(
            parent: _controller,
            curve: const Interval(0.7, 1.0, curve: Curves.easeInCubic),
          ),
        );

    _controller.forward();

    // Stage updates for UI changes
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _stage = 1);
    });
    Future.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _stage = 2);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _slideAnim,
      child: FadeTransition(
        opacity: _fadeAnim,
        child: Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF1C1C25),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF10B981), width: 2),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF10B981).withValues(alpha: 0.2),
                blurRadius: 20,
              ),
            ],
          ),
          child: Row(
            children: [
              ScaleTransition(
                scale: _scaleAnim,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: Color(0xFF10B981),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check, color: Colors.white, size: 24),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title.toUpperCase(),
                      style: GoogleFonts.orbitron(
                        color: Colors.white70,
                        fontSize: 10,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: _stage >= 1
                          ? Text(
                              'QUEST COMPLETED',
                              key: const ValueKey('completed'),
                              style: GoogleFonts.orbitron(
                                color: const Color(0xFF10B981),
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 2,
                              ),
                            )
                          : const SizedBox(height: 20),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
