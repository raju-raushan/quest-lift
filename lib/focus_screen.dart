import 'dart:async';
import 'dart:isolate';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:quest_lift/services/activity_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:installed_apps/app_info.dart';
import 'package:installed_apps/installed_apps.dart';
import 'package:quest_lift/widgets/base_scaffold.dart';
import 'package:quest_lift/xp_utils.dart';
import 'package:usage_stats/usage_stats.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  FORMATTING
// ─────────────────────────────────────────────────────────────────────────────
String formatTime(int s) {
  final m = (s ~/ 60).toString().padLeft(2, '0');
  final sec = (s % 60).toString().padLeft(2, '0');
  return '$m:$sec';
}

// ─────────────────────────────────────────────────────────────────────────────
//  TOP-LEVEL CALLBACK  (must be a top-level function, vm:entry-point required)
// ─────────────────────────────────────────────────────────────────────────────
@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(AppBlockTaskHandler());
}

// ─────────────────────────────────────────────────────────────────────────────
//  BACKGROUND TASK HANDLER
//  Runs in its own isolate — completely independent of the Flutter UI thread.
// ─────────────────────────────────────────────────────────────────────────────
class AppBlockTaskHandler extends TaskHandler {
  List<String> _blockedApps = [];
  bool _meetingModeActive = false;
  int _sessionEndEpoch = 0;
  String _questTitle = 'GENERAL FOCUS';

  // Own package — we NEVER block ourselves under any circumstance.
  static const _ownPackage = 'com.example.quest_lift';

  // Debounce: a blocked app must appear in TWO consecutive checks.
  String? _lastDetected;

  // ── Lifecycle ──────────────────────────────────────────────────────────────
  @override
  Future<void> onStart(DateTime timestamp, SendPort? sendPort) async {
    await _refreshState();
  }

  /// Fires every 1500 ms.
  @override
  Future<void> onRepeatEvent(DateTime timestamp, SendPort? sendPort) async {
    await _refreshState();

    // ── Update Notification with Remaining Time ──────────────────────────────
    if (_sessionEndEpoch > 0) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final remainingMillis = _sessionEndEpoch - now;

      if (remainingMillis > 0) {
        final remainingSeconds = (remainingMillis / 1000).ceil();
        final timeStr = formatTime(remainingSeconds);

        FlutterForegroundTask.updateService(
          notificationTitle: '🔒 MISSION: ${_questTitle.toUpperCase()}',
          notificationText:
              'TIME REMAINING — $timeStr | Restricted nodes: ${_blockedApps.length}',
        );
      } else {
        // Session ended
        sendPort?.send('timer_finished');
        
        // Final 'Success' notification (Task 3)
        FlutterForegroundTask.updateService(
          notificationTitle: '🏆 MISSION SUCCESS',
          notificationText: '[${_questTitle.toUpperCase()}] completed successfully!',
        );
      }
    }

    final detected = await _getForegroundApp();
    if (detected == null) {
      _lastDetected = null;
      return;
    }

    final isOwnApp =
        detected == _ownPackage ||
        detected.startsWith(_ownPackage) ||
        detected.contains('quest_lift') ||
        detected == 'com.android.systemui' ||
        detected.startsWith('com.android.launcher') ||
        detected.startsWith('com.google.android.packageinstaller');

    if (isOwnApp) {
      _lastDetected = null;
      return;
    }

    // Determine blocking logic
    bool shouldBlock = false;

    if (_meetingModeActive) {
      // Meeting Mode: Block everything EXCEPT Allowlist
      // Allowlist: Dialer, Contacts, Camera
      final lower = detected.toLowerCase();
      final isAllowed =
          lower.contains('dialer') ||
          lower.contains('phone') ||
          lower.contains('call') ||
          lower.contains('contact') ||
          lower.contains('camera');

      shouldBlock = !isAllowed;
    } else {
      // Normal Mode: Block only the blacklist
      shouldBlock = _blockedApps.contains(detected);
    }

    if (shouldBlock) {
      if (_lastDetected != detected) {
        // First time we see THIS blocked app — record it, do NOT yet snap back.
        // This prevents the flash loop where launchApp fires on every repeat.
        _lastDetected = detected;
      } else {
        // Second consecutive detection of the same blocked app — act once.
        sendPort?.send('blocked:$detected');
        FlutterForegroundTask.wakeUpScreen();
        FlutterForegroundTask.launchApp('/focus');
        // Reset so we don't repeatedly re-launch while user is reading the screen.
        _lastDetected = null;
      }
    } else {
      _lastDetected = null;
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, SendPort? sendPort) async {}

  @override
  void onNotificationButtonPressed(String id) {}

  @override
  void onNotificationPressed() {
    FlutterForegroundTask.wakeUpScreen();
    FlutterForegroundTask.launchApp('/focus');
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  /// Refreshes the block list (session + global blacklist) and the Override flag.
  Future<void> _refreshState() async {
    final sessionData = await FlutterForegroundTask.getData<String>(
      key: 'blockedApps',
    );
    final globalData = await FlutterForegroundTask.getData<String>(
      key: 'globalBlockedApps',
    );
    final mmData = await FlutterForegroundTask.getData<String>(
      key: 'meetingModeActive',
    );
    final endData = await FlutterForegroundTask.getData<String>(
      key: 'sessionEndEpoch',
    );
    final titleData = await FlutterForegroundTask.getData<String>(
      key: 'questTitle',
    );

    _meetingModeActive = mmData == 'true';
    _sessionEndEpoch = int.tryParse(endData ?? '0') ?? 0;
    _questTitle = titleData ?? 'GENERAL FOCUS';

    final sessionList = (sessionData != null && sessionData.isNotEmpty)
        ? sessionData.split(',')
        : <String>[];

    final globalList = (globalData != null && globalData.isNotEmpty)
        ? globalData.split(',')
        : <String>[];

    _blockedApps = {...sessionList, ...globalList}.toList();
  }

  Future<String?> _getForegroundApp() async {
    try {
      final now = DateTime.now();
      final stats = await UsageStats.queryUsageStats(
        now.subtract(const Duration(seconds: 3)),
        now,
      );
      if (stats.isEmpty) return null;
      UsageInfo? best;
      int bestTime = -1;
      for (final s in stats) {
        final t = int.tryParse(s.lastTimeUsed ?? '') ?? -1;
        if (t > bestTime) {
          bestTime = t;
          best = s;
        }
      }
      return best?.packageName;
    } catch (_) {
      return null;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  FOCUS SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class FocusScreen extends StatefulWidget {
  final int? initialMinutes;
  final bool autoStart;
  final String? questId;
  final int? xpReward;
  final String? questTitle;
  final String? questType;
  final String? videoUrl;
  final bool isContent;

  const FocusScreen({
    super.key,
    this.initialMinutes,
    this.autoStart = false,
    this.questId,
    this.xpReward,
    this.questTitle,
    this.questType,
    this.videoUrl,
    this.isContent = false,
  });

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> with WidgetsBindingObserver {
  // ── Theme ──────────────────────────────────────────────────────────────────
  static const _accent = Color(0xFF8B5CF6);
  static const _danger = Color(0xFFFF4C6A);
  static const _bg = Color(0xFF0B0616);
  static const _card = Color(0xFF1A1230);

  // ── Timer state ────────────────────────────────────────────────────────────
  int _selectedMinutes = 25;
  late int _remainingSeconds;
  Timer? _uiTimer;
  bool _isRunning = false;
  int _sessionEndEpoch = 0; // ms since epoch — source of truth for remaining time
  // Set to true when the background isolate fires 'timer_finished'.
  // Used in _endSession to avoid relying on _remainingSeconds (race condition).
  bool _questCompletedByTimer = false;

  // ── App blocking state ─────────────────────────────────────────────────────
  List<AppInfo> _installedApps = [];
  bool _loadingApps = false;
  List<String> _selectedPkgs = [];
  String _searchQuery = '';
  List<String> _defaultPkgs = [];
  bool _defaultsLoaded = false;

  // ── IPC ────────────────────────────────────────────────────────────────────
  ReceivePort? _receivePort;

  // ── PIP Video State ────────────────────────────────────────────────────────
  YoutubePlayerController? _ytController;
  bool _pipExpanded = false;
  bool _isFullscreen = false;
  Offset _pipOffset = const Offset(12, 100);

  // ── Remote Lock / Admin Override ─────────────────────────────────────────────
  StreamSubscription<DocumentSnapshot>? _remoteLockSub;
  bool _isOverrideActive = false;
  bool _hardcoreMode = false;

  bool _meetingModeActive = false;
  bool _isSleepingMode = false;
  TimeOfDay? _wakeUpTime;
  AppLifecycleState _lifecycleState = AppLifecycleState.resumed;

  // Persisted quest details
  String? _questId;
  int? _xpReward;
  String? _questTitle;
  String? _questType;

  // ── Lifecycle ──────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _questId = widget.questId;
    _xpReward = widget.xpReward;
    _questTitle = widget.questTitle;
    _questType = widget.questType;
    WidgetsBinding.instance.addObserver(this);
    if (widget.initialMinutes != null) {
      _selectedMinutes = widget.initialMinutes!;
    }
    _remainingSeconds = _selectedMinutes * 60;
    _initForegroundTask();
    _restoreRunningSession();
    _loadHardcoreMode();

    if (widget.autoStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_isRunning) _onStartFocusTapped();
      });
    }

    if (widget.videoUrl != null && widget.videoUrl!.isNotEmpty) {
      final videoId = YoutubePlayer.convertUrlToId(widget.videoUrl!);
      if (videoId != null) {
        _ytController = YoutubePlayerController(
          initialVideoId: videoId,
          flags: const YoutubePlayerFlags(
            autoPlay: false,
            mute: false,
            useHybridComposition: true,
            enableCaption: false,
            forceHD: false,
            disableDragSeek: false,
            loop: false,
            hideThumbnail: false,
            hideControls: false,
          ),
        );
        _ytController!.addListener(_ytFullscreenListener);
      }
    }

    _listenRemoteLock();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _uiTimer?.cancel();
    _receivePort?.close();
    _remoteLockSub?.cancel();
    _ytController?.removeListener(_ytFullscreenListener);
    _ytController?.dispose();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    setState(() {
      _lifecycleState = state;
    });

    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      if (_isRunning) {
        FlutterForegroundTask.saveData(key: 'questId', value: _questId ?? '');
        FlutterForegroundTask.saveData(key: 'xpReward', value: (_xpReward ?? 0).toString());
        FlutterForegroundTask.saveData(key: 'questTitle', value: _questTitle ?? 'GENERAL FOCUS');
        FlutterForegroundTask.saveData(key: 'questType', value: _questType ?? 'FOCUS');
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_isRunning && _sessionEndEpoch > 0) {
        final remainingMillis = _sessionEndEpoch - DateTime.now().millisecondsSinceEpoch;
        if (remainingMillis <= 0) {
          _questCompletedByTimer = true;
          _endSession();
        } else {
          setState(() {
            _remainingSeconds = (remainingMillis / 1000).ceil();
          });
        }
      }
    }
  }

  // ─── Init ──────────────────────────────────────────────────────────────────

  void _initForegroundTask() {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'focus_block_channel',
        channelName: 'Focus Mode',
        channelDescription:
            'Focus timer running — keep this to track your session.',
        channelImportance: NotificationChannelImportance.HIGH,
        priority: NotificationPriority.HIGH,
        iconData: const NotificationIconData(
          resType: ResourceType.mipmap,
          resPrefix: ResourcePrefix.ic,
          name: 'launcher',
        ),
        isSticky: true, // Persist notification (Task 4)
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: const ForegroundTaskOptions(
        interval: 1500,
        isOnceEvent: false,
        autoRunOnBoot: false,
        allowWakeLock: true,
        allowWifiLock: false,
      ),
    );
  }

  Future<void> _loadHardcoreMode() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (doc.exists && mounted) {
        setState(() {
          _hardcoreMode = doc.data()?['hardcoreFocus'] == true;
        });
      }
    }
  }

  void _listenRemoteLock() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    FirebaseFirestore.instance.collection('users').doc(uid).get().then((
      snap,
    ) async {
      if (!mounted) return;
      final alreadyLocked = snap.data()?['isRemoteLocked'] as bool? ?? false;
      final remoteApps =
          (snap.data()?['remoteLockedApps'] as List<dynamic>? ?? [])
              .cast<String>();

      if (alreadyLocked) {
        setState(() {
          _isOverrideActive = true;
        });
        await _doStartOverrideSession(remoteApps);
      }
    });

    _remoteLockSub = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .snapshots()
        .listen((snap) async {
          if (!snap.exists || !mounted) return;
          final locked = snap.data()?['isRemoteLocked'] as bool? ?? false;
          final meetingMode =
              snap.data()?['meetingModeActive'] as bool? ?? false;
          final remoteApps =
              (snap.data()?['remoteLockedApps'] as List<dynamic>? ?? [])
                  .cast<String>();

          final shouldLock = locked || meetingMode;

          if (shouldLock) {
            setState(() {
              _meetingModeActive = meetingMode;
              _isOverrideActive = true;
            });
            await _doStartOverrideSession(remoteApps);
          } else if (_isOverrideActive) {
            setState(() {
              _meetingModeActive = false;
              _isOverrideActive = false;
            });
            await _endSession(silent: true);
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Row(
                    children: const [
                      Icon(
                        Icons.lock_open_rounded,
                        color: Colors.greenAccent,
                        size: 18,
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Focus lock released by admin.',
                        style: TextStyle(color: Colors.greenAccent),
                      ),
                    ],
                  ),
                  backgroundColor: const Color(0xFF1A1230),
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  margin: const EdgeInsets.all(16),
                ),
              );
              Navigator.of(context).pop();
            }
          }
        });
  }

  Future<void> _doStartOverrideSession(List<String> remoteLockedApps) async {
    final hasPerms = await _ensureAllPermissions();
    if (!hasPerms || !mounted) return;

    await FlutterForegroundTask.saveData(key: 'forceBlock', value: 'true');
    await FlutterForegroundTask.saveData(
      key: 'meetingModeActive',
      value: _meetingModeActive.toString(),
    );
    await FlutterForegroundTask.saveData(
      key: 'blockedApps',
      value: remoteLockedApps.join(','),
    );
    final farFuture =
        (DateTime.now().millisecondsSinceEpoch + 1000 * 60 * 60 * 24)
            .toString();
    await FlutterForegroundTask.saveData(
      key: 'questTitle',
      value: 'ADMIN OVERRIDE',
    );
    await FlutterForegroundTask.saveData(
      key: 'sessionEndEpoch',
      value: farFuture,
    );

    bool started;
    if (await FlutterForegroundTask.isRunningService) {
      started = await FlutterForegroundTask.restartService();
    } else {
      started = await FlutterForegroundTask.startService(
        notificationTitle: '🔒 NEURAL OVERRIDE ACTIVE',
        notificationText: 'ADMIN PROTOCOL: All distraction nodes restricted.',
        callback: startCallback,
      );
    }
    if (!started) return;

    _registerReceivePort();
    if (mounted) setState(() => _isRunning = true);
  }

  Future<void> _restoreRunningSession() async {
    if (await FlutterForegroundTask.isRunningService) {
      final savedPkgs =
          await FlutterForegroundTask.getData<String>(key: 'blockedApps') ?? '';
      final savedEnd =
          await FlutterForegroundTask.getData<String>(key: 'sessionEndEpoch') ??
          '0';
      final mmData =
          await FlutterForegroundTask.getData<String>(key: 'meetingModeActive') ??
          'false';

      final endEpoch = int.tryParse(savedEnd) ?? 0;
      final remaining = endEpoch - DateTime.now().millisecondsSinceEpoch;

      if (remaining > 0) {
        _sessionEndEpoch = endEpoch; // store epoch for accurate countdown
        _selectedPkgs = savedPkgs.isNotEmpty ? savedPkgs.split(',') : [];
        _remainingSeconds = (remaining / 1000).ceil();
        _meetingModeActive = mmData == 'true';

        final savedId = await FlutterForegroundTask.getData<String>(key: 'questId');
        final savedXp = await FlutterForegroundTask.getData<String>(key: 'xpReward');
        final savedTitle = await FlutterForegroundTask.getData<String>(key: 'questTitle');
        final savedType = await FlutterForegroundTask.getData<String>(key: 'questType');
        
        if (savedId != null && savedId.isNotEmpty) _questId = savedId;
        if (savedXp != null && savedXp.isNotEmpty) _xpReward = int.tryParse(savedXp);
        if (savedTitle != null && savedTitle.isNotEmpty) _questTitle = savedTitle;
        if (savedType != null && savedType.isNotEmpty) _questType = savedType;

        _registerReceivePort();
        if (mounted) setState(() => _isRunning = true);
        _startUiCountdown();
      } else {
        await _endSession(silent: true);
      }
    }
  }

  // ─── Permissions ──────────────────────────────────────────────────────────

  Future<bool> _ensureAllPermissions() async {
    final usageGranted = await UsageStats.checkUsagePermission();
    if (usageGranted != true) {
      _showSnack(
        '⚠️ Grant "Usage Access" for QuestLift in Settings, then try again.',
        Colors.orange,
        duration: const Duration(seconds: 5),
      );
      await UsageStats.grantUsagePermission();
      return false;
    }

    final canDraw = await FlutterForegroundTask.canDrawOverlays;
    if (!canDraw) {
      _showSnack(
        '⚠️ Grant "Display over other apps" for QuestLift, then try again.',
        Colors.orange,
        duration: const Duration(seconds: 5),
      );
      await FlutterForegroundTask.openSystemAlertWindowSettings();
      return false;
    }

    final notifPerm = await FlutterForegroundTask.checkNotificationPermission();
    if (notifPerm != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }

    return true;
  }

  // ─── App loader ────────────────────────────────────────────────────────────

  Future<void> _loadInstalledApps() async {
    if (_installedApps.isNotEmpty && _defaultsLoaded) return;
    setState(() => _loadingApps = true);
    
    // Load defaults
    if (!_defaultsLoaded) {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        if (doc.exists) {
          final data = doc.data()!;
          if (data['settings'] != null && data['settings']['defaultApps'] != null) {
            _defaultPkgs = List<String>.from(data['settings']['defaultApps']);
            // Pre-select defaults ONLY when loading for the first time
            for (var pkg in _defaultPkgs) {
              if (!_selectedPkgs.contains(pkg)) {
                _selectedPkgs.add(pkg);
              }
            }
          }
        }
      }
      _defaultsLoaded = true;
    }

    final apps = await InstalledApps.getInstalledApps(
      excludeSystemApps: false,
      withIcon: true,
    );
    apps.sort((a, b) => a.name.compareTo(b.name));
    if (mounted) {
      setState(() {
        _installedApps = apps;
        _loadingApps = false;
      });
    }
  }

  // ─── App selector modal ────────────────────────────────────────────────────

  Future<void> _showAppSelector() async {
    _searchQuery = '';

    void Function(VoidCallback)? localSetModal;

    _loadInstalledApps().then((_) {
      if (localSetModal != null && mounted) {
        localSetModal!(() {});
      }
    });

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _card,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          localSetModal = setModal;

          final filteredApps = _installedApps
              .where(
                (app) =>
                    app.name.toLowerCase().contains(
                      _searchQuery.toLowerCase(),
                    ) ||
                    app.packageName.toLowerCase().contains(
                      _searchQuery.toLowerCase(),
                    ),
              )
              .toList();

          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.85,
            child: Column(
              children: [
                const SizedBox(height: 20),
                Text(
                  'DISTRACTION PROTOCOL',
                  style: GoogleFonts.orbitron(
                    color: _accent,
                    letterSpacing: 2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_selectedPkgs.length} app(s) selected',
                  style: const TextStyle(color: Colors.white38, fontSize: 12),
                ),

                // ── Search Bar ────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: TextField(
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    onChanged: (val) {
                      setModal(() {
                        _searchQuery = val;
                      });
                    },
                    decoration: InputDecoration(
                      hintText: 'Search apps...',
                      hintStyle: const TextStyle(color: Colors.white24),
                      prefixIcon: const Icon(
                        Icons.search,
                        color: _accent,
                        size: 20,
                      ),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    ),
                  ),
                ),

                const Divider(color: Colors.white10, height: 20),

                // ── List ──────────────────────────────────────────────
                Expanded(
                  child: _loadingApps
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const CircularProgressIndicator(color: _accent),
                              const SizedBox(height: 16),
                              Text(
                                'INITIALIZING SYSTEM...\nLOADING APPS',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.orbitron(
                                  color: _accent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 2,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          itemCount: filteredApps.length,
                          itemBuilder: (_, i) {
                            final app = filteredApps[i];
                            final isSelected = _selectedPkgs.contains(
                              app.packageName,
                            );
                            return ListTile(
                              leading: app.icon != null
                                  ? Image.memory(
                                      app.icon!,
                                      width: 36,
                                      height: 36,
                                      errorBuilder: (_, __, ___) => const Icon(
                                        Icons.android,
                                        color: Colors.white24,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.android,
                                      color: Colors.white24,
                                    ),
                              title: Text(
                                app.name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              subtitle: Text(
                                app.packageName,
                                style: const TextStyle(
                                  color: Colors.white24,
                                  fontSize: 10,
                                ),
                              ),
                              trailing: Checkbox(
                                value: isSelected,
                                activeColor: _accent,
                                side: const BorderSide(color: Colors.white30),
                                onChanged: (v) {
                                  setModal(() {
                                    setState(() {
                                      if (v == true) {
                                        _selectedPkgs.add(app.packageName);
                                      } else {
                                        _selectedPkgs.remove(app.packageName);
                                      }
                                    });
                                  });
                                },
                              ),
                            );
                          },
                        ),
                ),

                // ── Confirm button ────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _selectedPkgs.isEmpty
                            ? Colors.grey.shade800
                            : _accent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                      ),
                      onPressed: _selectedPkgs.isEmpty
                          ? null
                          : () {
                              Navigator.pop(ctx);
                              _doStartSession();
                            },
                      child: Text(
                        _selectedPkgs.isEmpty
                            ? 'SELECT APPS TO BLOCK'
                            : 'LOCK ${_selectedPkgs.length} APP(S) & START',
                        style: GoogleFonts.orbitron(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _onStartFocusTapped() async {
    final ok = await _ensureAllPermissions();
    if (!ok) return;

    if (_isSleepingMode) {
      _doStartSession();
    } else {
      await _showAppSelector();
    }
  }

  // ─── Session start (permissions already guaranteed by caller) ─────────────

  Future<void> _doStartSession() async {
    _sessionEndEpoch =
        DateTime.now().millisecondsSinceEpoch + _selectedMinutes * 60 * 1000;
    await FlutterForegroundTask.saveData(
      key: 'blockedApps',
      value: _selectedPkgs.join(','),
    );
    await FlutterForegroundTask.saveData(
      key: 'sessionEndEpoch',
      value: _sessionEndEpoch.toString(),
    );
    await FlutterForegroundTask.saveData(key: 'questTitle', value: _questTitle ?? 'GENERAL FOCUS');
    await FlutterForegroundTask.saveData(key: 'questId', value: _questId ?? '');
    await FlutterForegroundTask.saveData(key: 'xpReward', value: (_xpReward ?? 0).toString());
    await FlutterForegroundTask.saveData(key: 'questType', value: _questType ?? 'FOCUS');

    bool started;
    if (await FlutterForegroundTask.isRunningService) {
      started = await FlutterForegroundTask.restartService();
    } else {
      started = await FlutterForegroundTask.startService(
        notificationTitle: '🔒 FOCUS PROTOCOL INITIATED',
        notificationText:
            'Blocking ${_selectedPkgs.length} network nodes — Keep pushing, Operator!',
        callback: startCallback,
      );
    }

    if (!started) {
      _showSnack(
        '❌ Could not start focus service — check permissions.',
        Colors.redAccent,
      );
      return;
    }

    _registerReceivePort();

    if (mounted) setState(() => _isRunning = true);
    await _saveMeetingModeState();
    _startUiCountdown();

    Fluttertoast.showToast(
      msg:
          'FOCUS ACTIVE: Challenge poora hone ke baad hi ise use kar sakte ho!',
      toastLength: Toast.LENGTH_LONG,
      gravity: ToastGravity.BOTTOM,
      backgroundColor: _accent,
      textColor: Colors.black,
      fontSize: 14.0,
    );
  }

  void _registerReceivePort() {
    _receivePort?.close();
    final port = FlutterForegroundTask.receivePort;
    if (port == null) return;
    _receivePort = port;
    _receivePort!.listen((data) {
      if (!mounted) return;
      if (data is String) {
        if (data.startsWith('blocked:')) {
          final pkg = data.substring('blocked:'.length);
          _showBlockFeedback(pkg);
        } else if (data == 'timer_finished') {
          // Mark completion BEFORE calling _endSession so the flag
          // is set even if _remainingSeconds hasn't hit 0 in the UI yet.
          _questCompletedByTimer = true;
          _endSession();
        }
      }
    });
  }

  void _startUiCountdown() {
    _uiTimer?.cancel();
    _uiTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      // ── Epoch-based calculation: always derived from wall clock ───────────
      // This ensures the countdown stays accurate even after the app is
      // minimized, the screen is locked, or the system suspends the UI thread.
      final int remaining;
      if (_sessionEndEpoch > 0) {
        final diff = _sessionEndEpoch - DateTime.now().millisecondsSinceEpoch;
        remaining = diff > 0 ? (diff / 1000).ceil() : 0;
      } else {
        // Fallback: decrement (no epoch stored yet)
        remaining = _remainingSeconds > 0 ? _remainingSeconds - 1 : 0;
      }

      setState(() => _remainingSeconds = remaining);

      if (remaining <= 0) {
        t.cancel();
        _endSession();
      }
    });
  }

  // ─── Session end ───────────────────────────────────────────────────────────

  Future<void> _completeQuest() async {
    if (_questId == null || _xpReward == null) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final userRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid);
      final questRef = userRef.collection('quests').doc(_questId);

      String? tierUpMsg;

      await FirebaseFirestore.instance.runTransaction((txn) async {
        final userSnap = await txn.get(userRef);
        final questSnap = await txn.get(questRef);

        if ((questSnap.data()?['status'] as String?) == 'completed') return;

        final currentXp = (userSnap.data()?['xp'] as num?)?.toInt() ?? 0;
        final newXp = currentXp + _xpReward!;
        final newLevel = XpUtils.currentLevel(newXp);
        tierUpMsg = XpUtils.checkTierUp(currentXp, newXp);

        txn.update(userRef, {'xp': newXp, 'level': newLevel});
        txn.update(questRef, {
          'status': 'completed',
          'completedAt': FieldValue.serverTimestamp(),
        });
      });

      // Log outcome in history (Task 1)
      await ActivityService.logQuestOutcome(
        questId: _questId!,
        title: _questTitle ?? 'General Focus',
        type: _questType ?? 'FOCUS',
        success: true,
        xp: _xpReward ?? 0,
      );

      if (!mounted) return;

      if (tierUpMsg != null) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => AlertDialog(
            backgroundColor: const Color(0xFF1A1230),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: Colors.cyanAccent),
            ),
            title: Text(
              "TIER UPGRADE",
              style: GoogleFonts.orbitron(
                color: _accent,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
            ),
            content: Text(
              '$tierUpMsg\n\nAwesome progress, Operator!',
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context); // Close dialog
                  Navigator.pop(context, true); // Pop screen
                },
                child: Text(
                  "ACCESS NEW TIER",
                  style: GoogleFonts.orbitron(
                    color: _accent,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      } else {
        // Show general completion alert (Task 1)
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => AlertDialog(
            backgroundColor: const Color(0xFF1A1230),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: Colors.greenAccent),
            ),
            title: Text(
              "MISSION ACCOMPLISHED",
              style: GoogleFonts.orbitron(
                color: Colors.greenAccent,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
            ),
            content: Text(
              '${_questTitle?.toUpperCase() ?? "GENERAL FOCUS"} COMPLETED.\n\n+$_xpReward XP awarded to your vault.',
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context); // Close dialog
                  Navigator.pop(context, true); // Pop screen with true
                },
                child: Text(
                  "CONTINUE",
                  style: GoogleFonts.orbitron(
                    color: Colors.greenAccent,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      debugPrint('Error completing focus quest: $e');
    }
  }

  Future<void> _endSession({bool silent = false}) async {
    // Use the epoch-based check OR the flag set by the background isolate
    // to determine whether the session was completed (not aborted).
    final epochFinished = _sessionEndEpoch > 0 &&
        DateTime.now().millisecondsSinceEpoch >= _sessionEndEpoch;
    final bool wasCompleted =
        (_questCompletedByTimer || epochFinished || _remainingSeconds <= 0) &&
        _questId != null;

    if (!silent && _hardcoreMode && !wasCompleted) {
      Fluttertoast.showToast(
        msg: "HARDCORE FOCUS: NO ABORT ALLOWED",
        backgroundColor: Colors.red,
        textColor: Colors.white,
        gravity: ToastGravity.CENTER,
      );
      return;
    }

    _uiTimer?.cancel();
    _receivePort?.close();
    _receivePort = null;
    _questCompletedByTimer = false; // reset for next session

    await FlutterForegroundTask.stopService();
    await FlutterForegroundTask.saveData(key: 'blockedApps', value: '');
    await FlutterForegroundTask.saveData(key: 'sessionEndEpoch', value: '0');

    if (mounted) {
      setState(() {
        _isRunning = false;
        _selectedPkgs.clear();
        _remainingSeconds = _selectedMinutes * 60;
      });
      if (!silent) {
        if (wasCompleted) {
          // _completeQuest() will show the dialog and pop the screen with true.
          // Do NOT call _showSnack after it — the screen will be gone.
          await _completeQuest();
        } else {
          // Session aborted — log failure and inform the user.
          if (_questId != null) {
            await ActivityService.logQuestOutcome(
              questId: _questId!,
              title: _questTitle ?? 'General Focus',
              type: _questType ?? 'FOCUS',
              success: false,
            );
          }
          _showSnack('Session ended. Mission aborted.', Colors.orange);
        }
      }
    }
  }

  Future<void> _saveMeetingModeState() async {
    await FlutterForegroundTask.saveData(
      key: 'meetingModeActive',
      value: _meetingModeActive.toString(),
    );
  }

  Future<void> _onSleepingModeTapped() async {
    if (_isRunning) return;

    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: _accent,
              onPrimary: Colors.white,
              surface: _card,
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      if (!mounted) return;
      final now = DateTime.now();
      var wakeUpDateTime =
          DateTime(now.year, now.month, now.day, picked.hour, picked.minute);

      // If picked time is before current time, assume it's for the next day
      if (wakeUpDateTime.isBefore(now)) {
        wakeUpDateTime = wakeUpDateTime.add(const Duration(days: 1));
      }

      final diffInSeconds = wakeUpDateTime.difference(now).inSeconds;

      setState(() {
        _wakeUpTime = picked;
        _isSleepingMode = true;
        _meetingModeActive = true;
        _selectedMinutes = (diffInSeconds / 60).ceil();
        _remainingSeconds = diffInSeconds;
      });

      _showSnack(
        '🌙 Sleeping Mode Ready: Wake up at ${picked.format(context)}',
        _accent,
      );
    }
  }

  // ─── Feedback helpers ──────────────────────────────────────────────────────

  Future<void> _applyHardcorePenalty() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final userRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid);
      if (_hardcoreMode) {
        final snap = await userRef.get();
        final currentXp = (snap.data()?['xp'] as num?)?.toInt() ?? 0;
        final newXp = (currentXp - 10).clamp(0, double.infinity).toInt();
        final newLevel = XpUtils.currentLevel(newXp);

        await userRef.update({'xp': newXp, 'level': newLevel});

        Fluttertoast.showToast(
          msg: "HARDCORE MODE: -10 XP PENALTY",
          backgroundColor: Colors.red,
          textColor: Colors.white,
          gravity: ToastGravity.TOP,
        );
      }
    } catch (e) {
      debugPrint('Error applying hardcore penalty: $e');
    }
  }

  void _showBlockFeedback(String pkg) {
    final app = _installedApps.where((a) => a.packageName == pkg).firstOrNull;
    final label = app?.name ?? pkg;

    _showSnack(
      '🚫 "$label" is blocked during Focus Mode!',
      _danger,
      duration: const Duration(seconds: 2),
    );
    _applyHardcorePenalty();
  }

  void _showSnack(
    String message,
    Color color, {
    Duration duration = const Duration(seconds: 3),
  }) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: color,
        duration: duration,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // ─── Formatting ────────────────────────────────────────────────────────────

  String formatTime(int s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  // ─── UI ───────────────────────────────────────────────────────────────────

  Future<void> _showExitConfirmation() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          "EXIT FOCUS MODE?",
          style: GoogleFonts.orbitron(
            color: _danger,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          _hardcoreMode
              ? "HARDCORE MODE ACTIVE: Aborting will penalize your XP! Are you sure?"
              : "Your focus timer will stop. Are you sure you want to exit?",
          style: const TextStyle(color: Colors.white, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(
              "RESUME",
              style: TextStyle(color: Colors.white54),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              "EXIT",
              style: TextStyle(color: _danger, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await _endSession();
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    // If life cycle state is not resumed, hide the content (Task 3)
    if (_lifecycleState != AppLifecycleState.resumed) {
      return const Scaffold(backgroundColor: Color(0xFF0B0616), body: SizedBox.shrink());
    }

    final progress =
        _remainingSeconds / (_selectedMinutes * 60).clamp(1, double.infinity);
    final ringColor = _isRunning ? _danger : _accent;

    final bodyContent = SafeArea(
      child: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 22,
              vertical: 18,
            ),
            child: Column(
              children: [
                if (_questTitle != null)
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 24),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: _accent.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _accent.withValues(alpha: 0.3)),
                        boxShadow: [
                          BoxShadow(
                            color: _accent.withValues(alpha: 0.2),
                            blurRadius: 10,
                            spreadRadius: -2,
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Text(
                            'ACTIVE MISSION',
                            style: GoogleFonts.orbitron(
                              color: _accent,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _questTitle!.toUpperCase(),
                            style: GoogleFonts.orbitron(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: Text(
                        _isRunning
                            ? '● BLOCKING ${_selectedPkgs.length} APP(S)'
                            : '● SYSTEM_ACTIVE // FOCUS',
                        key: ValueKey(_isRunning),
                        style: GoogleFonts.orbitron(
                          color: _isRunning
                              ? _danger
                              : _accent.withValues(alpha: 0.8),
                          fontSize: 10,
                          letterSpacing: 1.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        if (_ytController != null)
                          GestureDetector(
                            onTap: () => setState(
                              () => _pipExpanded = !_pipExpanded,
                            ),
                            child: Container(
                              margin: const EdgeInsets.only(right: 10),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.red.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.redAccent.withValues(alpha: 0.5),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.play_circle_fill,
                                    color: Colors.redAccent,
                                    size: 14,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _pipExpanded
                                        ? 'HIDE VIDEO'
                                        : 'SHOW PIP',
                                    style: GoogleFonts.orbitron(
                                      color: Colors.redAccent,
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        Icon(
                          _isRunning
                              ? Icons.shield
                              : Icons.battery_charging_full,
                          color: _isRunning ? _danger : Colors.white54,
                          size: 18,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 44),

                Stack(
                  alignment: Alignment.center,
                  children: [
                    if (_meetingModeActive) ...[
                      // Pulsing UI for Meeting Mode
                      SizedBox(
                        width: 260,
                        height: 260,
                        child: CircularProgressIndicator(
                          value: null, // Indeterminate
                          strokeWidth: 6,
                          backgroundColor: Colors.purple.withValues(alpha: 0.1),
                          valueColor: const AlwaysStoppedAnimation(
                            Colors.purpleAccent,
                          ),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.groups_3_rounded,
                            size: 48,
                            color: Colors.purpleAccent,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'MEETING MODE',
                            style: GoogleFonts.orbitron(
                              color: Colors.purpleAccent,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 2,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'ACTIVE',
                            style: GoogleFonts.orbitron(
                              color: Colors.white,
                              fontSize: 12,
                              letterSpacing: 4,
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      SizedBox(
                        width: 260,
                        height: 260,
                        child: CircularProgressIndicator(
                          value: progress.clamp(0.0, 1.0),
                          strokeWidth: 10,
                          backgroundColor: Colors.white10,
                          valueColor: AlwaysStoppedAnimation(
                            _isOverrideActive
                                ? const Color(0xFFFF4C6A)
                                : ringColor,
                          ),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _isOverrideActive
                                ? 'ADMIN OVERRIDE'
                                : (_isRunning
                                      ? 'FOCUS LOCKED'
                                      : 'REMAINING'),
                            style: GoogleFonts.orbitron(
                              color: _isOverrideActive
                                  ? const Color(0xFFFF4C6A)
                                  : ringColor,
                              letterSpacing: 4,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            formatTime(_remainingSeconds),
                            style: GoogleFonts.orbitron(
                              fontSize: 46,
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (_isRunning)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                _isOverrideActive
                                    ? 'WAITING FOR ADMIN RELEASE'
                                    : '${_selectedPkgs.length} app(s) blocked',
                                style: GoogleFonts.orbitron(
                                  color: _isOverrideActive
                                      ? const Color(0xFFFF4C6A)
                                      : Colors.white38,
                                  fontSize: 10,
                                  fontWeight: _isOverrideActive
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  letterSpacing: _isOverrideActive
                                      ? 1.5
                                      : 2,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 48),

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _card,
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.05),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.remove,
                          color: Colors.white70,
                        ),
                        onPressed: _isRunning
                            ? null
                            : () => setState(() {
                                if (_selectedMinutes > 1) {
                                  _selectedMinutes--;
                                  _remainingSeconds = _selectedMinutes * 60;
                                }
                              }),
                      ),
                      Text(
                        '$_selectedMinutes MIN',
                        style: GoogleFonts.orbitron(
                          fontSize: 18,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add, color: Colors.white70),
                        onPressed: _isRunning
                            ? null
                            : () => setState(() {
                                _selectedMinutes++;
                                _remainingSeconds = _selectedMinutes * 60;
                              }),
                      ),
                    ],
                  ),
                ),
                if (!_isRunning) ...[
                  const SizedBox(height: 20),
                  GestureDetector(
                    onTap: _onSleepingModeTapped,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      decoration: BoxDecoration(
                        color: _isSleepingMode
                            ? _accent.withValues(alpha: .2)
                            : _card,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _isSleepingMode
                              ? _accent.withValues(alpha: .5)
                              : Colors.white.withValues(alpha: 0.05),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _isSleepingMode
                                ? Icons.nights_stay_rounded
                                : Icons.bedtime_outlined,
                            color: _isSleepingMode ? _accent : Colors.white54,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'SLEEPING MODE',
                                  style: GoogleFonts.orbitron(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (_isSleepingMode && _wakeUpTime != null)
                                  Text(
                                    'WAKE UP AT: ${_wakeUpTime!.format(context)}',
                                    style: const TextStyle(
                                      color: _accent,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  )
                                else
                                  const Text(
                                    'Define wake up time & restrict usage',
                                    style: TextStyle(
                                      color: Colors.white38,
                                      fontSize: 10,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Switch(
                            value: _isSleepingMode,
                            activeThumbColor: _accent,
                            onChanged: (v) {
                              if (v) {
                                _onSleepingModeTapped();
                              } else {
                                setState(() {
                                  _isSleepingMode = false;
                                  _meetingModeActive = false;
                                  _selectedMinutes = 25;
                                  _remainingSeconds = 25 * 60;
                                });
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 36),

                SizedBox(
                  width: double.infinity,
                  height: 60,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: _isRunning
                          ? null
                          : LinearGradient(
                              colors: [_accent, _accent.withValues(alpha: 0.7)],
                            ),
                      borderRadius: BorderRadius.circular(20),
                      color: _isRunning ? Colors.white10 : null,
                      boxShadow: _isRunning
                          ? null
                          : [
                              BoxShadow(
                                color: _accent.withValues(alpha: 0.4),
                                blurRadius: 20,
                                offset: const Offset(0, 8),
                              ),
                            ],
                    ),
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      icon: Icon(
                        _isRunning
                            ? Icons.lock_outline
                            : (_isSleepingMode
                                ? Icons.nights_stay_rounded
                                : Icons.flash_on_rounded),
                        color: _isRunning ? Colors.white38 : Colors.white,
                      ),
                      label: Text(
                        _isRunning
                            ? 'PROTOCOL ACTIVE'
                            : (_isSleepingMode ? 'INITIATE SLEEP' : 'START FOCUS'),
                        style: GoogleFonts.orbitron(
                          color: _isRunning ? Colors.white38 : Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2,
                        ),
                      ),
                      onPressed: _isRunning ? null : () {
                        if (_isSleepingMode) {
                          _doStartSession();
                        } else {
                          _onStartFocusTapped();
                        }
                      },
                    ),
                  ),
                ),

                if (_isRunning && !_isOverrideActive) ...[
                  const SizedBox(height: 16),
                  Opacity(
                    opacity: _hardcoreMode ? 0.4 : 1.0,
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(
                            color: _danger.withValues(alpha: 0.5),
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        icon: Icon(
                          Icons.stop_circle_outlined,
                          color: _danger.withValues(alpha: 0.8),
                          size: 20,
                        ),
                        label: Text(
                          _hardcoreMode
                              ? 'LOCK PROTOCOL ACTIVE'
                              : 'ABORT PROTOCOL',
                          style: GoogleFonts.orbitron(
                            color: _danger.withValues(alpha: 0.8),
                            letterSpacing: 2,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onPressed: _hardcoreMode
                            ? () {
                                Fluttertoast.showToast(
                                  msg: "HARDCORE MODE: CANNOT ABORT",
                                  backgroundColor: Colors.red,
                                  textColor: Colors.white,
                                  gravity: ToastGravity.CENTER,
                                );
                              }
                            : () => _showExitConfirmation(),
                      ),
                    ),
                  ),
                ],

                if (_ytController != null && _pipExpanded)
                  const SizedBox(height: 220),
              ],
            ),
          ),

          if (_ytController != null && _pipExpanded)
            _buildPipOverlay(context),
        ],
      ),
    );

    if (widget.isContent) return bodyContent;

    return PopScope(
      canPop: !_isRunning && !_isOverrideActive,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (!_isOverrideActive) {
          _showExitConfirmation();
        }
      },
      child: BaseScaffold(
        backgroundColor: _bg,
        showAiFab: false,
        body: bodyContent,
      ),
    );
  }

  void _ytFullscreenListener() {
    if (_ytController == null) return;
    final wantsFullscreen = _ytController!.value.isFullScreen;
    if (wantsFullscreen && !_isFullscreen) {
      _enterFullscreen();
    } else if (!wantsFullscreen && _isFullscreen) {
      _exitFullscreen();
    }
  }

  void _enterFullscreen() {
    setState(() => _isFullscreen = true);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  void _exitFullscreen() {
    setState(() => _isFullscreen = false);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  Widget _buildPipOverlay(BuildContext context) {
    if (_isFullscreen) {
      return Positioned.fill(
        child: Container(
          color: Colors.black,
          child: Stack(
            alignment: Alignment.center,
            children: [
              LayoutBuilder(
                builder: (ctx, constraints) => SizedBox(
                  width: constraints.maxWidth,
                  height: constraints.maxHeight,
                  child: YoutubePlayer(
                    controller: _ytController!,
                    showVideoProgressIndicator: true,
                    progressIndicatorColor: _accent,
                    onEnded: (_) => _exitFullscreen(),
                  ),
                ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: GestureDetector(
                  onTap: _exitFullscreen,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.fullscreen_exit,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 12,
                left: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _isRunning
                          ? _danger.withValues(alpha: 0.7)
                          : _accent.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.timer,
                        color: _isRunning ? _danger : _accent,
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        formatTime(_remainingSeconds),
                        style: GoogleFonts.orbitron(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final screenW = MediaQuery.of(context).size.width;
    final screenH = MediaQuery.of(context).size.height;
    const pipW = 240.0;
    const pipH = 148.0;

    return Positioned(
      left: _pipOffset.dx.clamp(0, screenW - pipW),
      top: _pipOffset.dy.clamp(0, screenH - pipH - 80),
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            _pipOffset = Offset(
              (_pipOffset.dx + details.delta.dx).clamp(0, screenW - pipW),
              (_pipOffset.dy + details.delta.dy).clamp(0, screenH - pipH - 80),
            );
          });
        },
        child: Material(
          color: Colors.transparent,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: pipW,
                height: pipH,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.6),
                      blurRadius: 20,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: YoutubePlayer(
                    controller: _ytController!,
                    showVideoProgressIndicator: true,
                    progressIndicatorColor: _accent,
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Container(
                  height: 26,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(16),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(left: 8),
                        child: Icon(
                          Icons.drag_indicator,
                          color: Colors.white38,
                          size: 15,
                        ),
                      ),
                      Row(
                        children: [
                          GestureDetector(
                            onTap: _enterFullscreen,
                            child: const Padding(
                              padding: EdgeInsets.only(right: 10),
                              child: Icon(
                                Icons.fullscreen,
                                color: Colors.white70,
                                size: 17,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setState(() => _pipExpanded = false),
                            child: const Padding(
                              padding: EdgeInsets.only(right: 8),
                              child: Icon(
                                Icons.close,
                                color: Colors.white54,
                                size: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
