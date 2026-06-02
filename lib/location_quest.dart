import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:quest_lift/xp_utils.dart';
import 'package:quest_lift/services/activity_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  QUEST LOG SCREEN  – Live navigation + geofencing for MOVEMENT quests
//
//  Map features:
//    • Real OpenStreetMap tiles (dark Carto theme)
//    • Blue pulsing dot = user's live position
//    • Red pin       = destination
//    • Purple polyline = walking route (OSRM free API, no key needed)
//    • Green ring    = 100 m geofence
//    • Route refreshes every 30 s + on significant movement
// ─────────────────────────────────────────────────────────────────────────────

class QuestLogScreen extends StatefulWidget {
  final String questId;
  final String questTitle;
  final int xpReward;
  final double targetLat;
  final double targetLng;

  const QuestLogScreen({
    super.key,
    required this.questId,
    required this.questTitle,
    required this.xpReward,
    required this.targetLat,
    required this.targetLng,
  });

  @override
  State<QuestLogScreen> createState() => _QuestLogScreenState();
}

class _QuestLogScreenState extends State<QuestLogScreen>
    with TickerProviderStateMixin {
  // ── Theme ──────────────────────────────────────────────────────────────────
  static const bgColor = Color(0xFF09090C);
  static const surfaceColor = Color(0xFF13131A);
  static const neonPurple = Color(0xFFA855F7);
  static const dangerRed = Color(0xFFEF4444);
  static const neonGreen = Color(0xFF22C55E);
  static const neonBlue = Color(0xFF3B82F6);

  /// Geofence radius in metres — user must be within this distance to complete
  static const double _geofenceRadius = 100.0;

  // ── Location state ─────────────────────────────────────────────────────────
  bool _isLoading = true;
  bool _isLocked = true;
  bool _isCompleting = false;
  bool _hasAutoCompleted = false; // fire _completeQuest only once on arrival
  double _distanceMeters = double.infinity;
  String _statusMessage = 'Fetching satellite data…';

  Position? _currentPosition;
  StreamSubscription<Position>? _positionSub;

  // ── Map ────────────────────────────────────────────────────────────────────
  final MapController _mapController = MapController();
  bool _mapReady = false;

  // ── Route (OSRM polyline) ──────────────────────────────────────────────────
  List<LatLng> _routePoints = [];
  bool _fetchingRoute = false;
  Timer? _routeTimer;
  DateTime? _lastRouteFetch;

  /// Straight line from user to target — shown instantly while OSRM loads
  List<LatLng> get _straightLine {
    if (_currentPosition == null) return [];
    return [
      LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
      _targetLatLng,
    ];
  }

  // ── Permission / error state ───────────────────────────────────────────────
  bool _permissionDenied = false; // shows retry UI in nav panel

  // ── Pulse animation for user dot ───────────────────────────────────────────
  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;

  // ── Helpers ────────────────────────────────────────────────────────────────
  LatLng get _targetLatLng => LatLng(widget.targetLat, widget.targetLng);

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();

    // Pulse animation
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    _pulseAnim = Tween<double>(
      begin: 0.6,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));

    // IMPORTANT: defer to post-frame so the widget tree is fully mounted
    // before any permission dialog is shown — otherwise Android silently
    // drops the dialog when called synchronously from initState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startLocationMonitoring();
    });

    // Refresh route every 30 s — short enough to keep route current while
    // the user is walking.
    _routeTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_isLocked) _fetchRoute();
    });
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _routeTimer?.cancel();
    _pulseCtrl.dispose();
    super.dispose();
  }

  // ── Custom permission rationale dialog ─────────────────────────────────────

  /// Shows a custom in-app alert explaining why location is needed.
  ///   - [permanentlyDenied] = true  → shows "Open Settings" (no system dialog follows)
  ///   - [permanentlyDenied] = false → returns true if user wants to proceed to system dialog
  Future<bool?> _showPermissionDialog({required bool permanentlyDenied}) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: neonPurple.withValues(alpha: 0.35)),
            boxShadow: [
              BoxShadow(
                color: neonPurple.withValues(alpha: 0.18),
                blurRadius: 32,
                spreadRadius: 2,
              ),
            ],
          ),
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Icon ────────────────────────────────────────────────────
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: neonPurple.withValues(alpha: 0.12),
                  border: Border.all(
                    color: neonPurple.withValues(alpha: 0.45),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.location_on,
                  color: neonPurple,
                  size: 30,
                ),
              ),
              const SizedBox(height: 20),

              // ── Title ───────────────────────────────────────────────────
              Text(
                'LOCATION ACCESS',
                style: GoogleFonts.orbitron(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 12),

              // ── Body ────────────────────────────────────────────────────
              Text(
                permanentlyDenied
                    ? 'Location permission was permanently denied.\n\nTo track your movement quest, please open Settings and grant Location permission for QuestLift.'
                    : 'QuestLift needs your location to:\n\n• Measure your distance to the objective\n• Show your live position on the map\n• Unlock the quest when you arrive',
                style: const TextStyle(
                  color: Colors.white60,
                  fontSize: 13,
                  height: 1.6,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),

              // ── Buttons ─────────────────────────────────────────────────
              if (permanentlyDenied) ...[
                // Only "Open Settings" makes sense here
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: neonPurple,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.settings, size: 18),
                    label: Text(
                      'Open Settings',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx, false);
                      openAppSettings();
                    },
                  ),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text(
                    'Maybe Later',
                    style: TextStyle(color: Colors.white38, fontSize: 13),
                  ),
                ),
              ] else ...[
                // "Allow" triggers system dialog; "Not Now" dismisses
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: neonPurple,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 6,
                      shadowColor: neonPurple.withValues(alpha: 0.5),
                    ),
                    icon: const Icon(Icons.location_on, size: 18),
                    label: Text(
                      'Allow Location Access',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    onPressed: () => Navigator.pop(ctx, true),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white54,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(
                      'Not Now',
                      style: GoogleFonts.inter(fontSize: 13),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ── Location logic ─────────────────────────────────────────────────────────

  Future<void> _startLocationMonitoring() async {
    if (!mounted) return;

    // Small delay ensures the Navigator is fully ready before we call
    // showDialog — without this, dialogs can be silently dropped on some
    // Android versions when triggered immediately after build.
    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;

    // ── Step 1: GPS service check ────────────────────────────────────────
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (!mounted) return;
      // Show styled dialog asking user to enable GPS
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        barrierColor: Colors.black.withValues(alpha: 0.85),
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 28),
          child: Container(
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: dangerRed.withValues(alpha: 0.4)),
              boxShadow: [
                BoxShadow(
                  color: dangerRed.withValues(alpha: 0.15),
                  blurRadius: 32,
                ),
              ],
            ),
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: dangerRed.withValues(alpha: 0.12),
                    border: Border.all(
                      color: dangerRed.withValues(alpha: 0.45),
                      width: 1.5,
                    ),
                  ),
                  child: const Icon(Icons.gps_off, color: dangerRed, size: 30),
                ),
                const SizedBox(height: 20),
                Text(
                  'GPS IS OFF',
                  style: GoogleFonts.orbitron(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'QuestLift needs GPS to measure your distance to the quest destination.\n\nPlease turn on Location / GPS in your device settings.',
                  style: TextStyle(
                    color: Colors.white60,
                    fontSize: 13,
                    height: 1.6,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: neonPurple,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.gps_fixed, size: 18),
                    label: Text(
                      'Enable GPS',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await Geolocator.openLocationSettings();
                      // Re-try monitoring after returning from settings
                      if (mounted) _startLocationMonitoring();
                    },
                  ),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text(
                    'Maybe Later',
                    style: TextStyle(color: Colors.white38, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return;
    }

    // ── Step 2: Show rationale dialog, then request permission ───────────
    PermissionStatus status = await Permission.locationWhenInUse.status;

    if (status.isGranted) {
      // Already granted — skip dialogs
    } else if (status.isPermanentlyDenied) {
      // Can't request again — guide user to settings
      if (!mounted) return;
      await _showPermissionDialog(permanentlyDenied: true);
      // Re-check after returning from settings
      status = await Permission.locationWhenInUse.status;
    } else {
      // Denied or not yet asked — show our rationale dialog first
      if (!mounted) return;
      final shouldRequest = await _showPermissionDialog(
        permanentlyDenied: false,
      );
      if (shouldRequest == true) {
        status = await Permission.locationWhenInUse.request();
      } else {
        // User dismissed our dialog without allowing
        if (mounted) {
          setState(() => _permissionDenied = true);
          _setStatus(
            'Location access is needed to track your quest. Tap retry.',
            locked: true,
            loading: false,
          );
        }
        return;
      }
    }

    if (!mounted) return;

    if (status.isPermanentlyDenied) {
      setState(() => _permissionDenied = true);
      _setStatus(
        'Location permission permanently denied. Open Settings to enable it.',
        locked: true,
        loading: false,
      );
      return;
    }

    if (!status.isGranted) {
      setState(() => _permissionDenied = true);
      _setStatus(
        'Location permission denied. Tap retry to try again.',
        locked: true,
        loading: false,
      );
      return;
    }

    // Permission granted — clear any prior error state
    if (mounted) setState(() => _permissionDenied = false);

    // ── Step 3: Initial GPS fix ──────────────────────────────────────────
    if (mounted) setState(() => _isLoading = true);

    try {
      final initial = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      if (!mounted) return;
      _updateDistance(initial);
      await _fetchRoute();
      _fitMapToBothPoints();
    } catch (e) {
      debugPrint('Initial GPS fix error: $e');
      if (mounted) {
        _setStatus('Could not get GPS fix: $e', locked: true, loading: false);
      }
      return;
    }

    // ── Step 4: Live stream ──────────────────────────────────────────────
    _positionSub =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10, // fire every 10 m of movement
          ),
        ).listen(
          (pos) {
            _updateDistance(pos);
            // Re-fetch route at most once every 60 s on position updates
            final now = DateTime.now();
            if (_lastRouteFetch == null ||
                now.difference(_lastRouteFetch!).inSeconds > 60) {
              _lastRouteFetch = now;
              _fetchRoute();
            }
          },
          onError: (e) {
            debugPrint('Position stream error: $e');
          },
        );
  }

  void _updateDistance(Position pos) {
    final dist = Geolocator.distanceBetween(
      pos.latitude,
      pos.longitude,
      widget.targetLat,
      widget.targetLng,
    );

    if (!mounted) return;

    final nowInRange = dist <= _geofenceRadius;

    setState(() {
      _currentPosition = pos;
      _distanceMeters = dist;
      _isLoading = false;
      _isLocked = !nowInRange;
      _statusMessage = nowInRange
          ? '✅ Destination reached! Completing quest…'
          : 'You are ${_formatDistance(dist)} from the objective. Keep moving.';
    });

    // ── Auto-complete the moment the user first enters the geofence ─────────
    if (nowInRange && !_hasAutoCompleted && !_isCompleting) {
      _hasAutoCompleted = true;
      // Small delay so the UI can paint the "Destination reached" status
      // before the completion dialog appears
      Future.delayed(const Duration(milliseconds: 800), _completeQuest);
    }

    // Keep user dot centred on the map
    if (_mapReady) {
      _mapController.move(
        LatLng(pos.latitude, pos.longitude),
        _mapController.camera.zoom,
      );
    }
  }

  // ── OSRM Route fetch ───────────────────────────────────────────────────────

  Future<void> _fetchRoute() async {
    if (_currentPosition == null || _fetchingRoute) return;
    _fetchingRoute = true;

    try {
      final userLat = _currentPosition!.latitude;
      final userLng = _currentPosition!.longitude;

      // OSRM walking profile — free, no API key
      final uri = Uri.parse(
        'https://router.project-osrm.org/route/v1/foot/'
        '$userLng,$userLat;${widget.targetLng},${widget.targetLat}'
        '?overview=full&geometries=geojson',
      );
      final response = await http
          .get(uri, headers: {'User-Agent': 'QuestLift-App/1.0'})
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final routes = data['routes'] as List<dynamic>?;
        if (routes != null && routes.isNotEmpty) {
          final coords =
              (routes[0]['geometry']['coordinates'] as List<dynamic>);
          final points = coords
              .map(
                (c) =>
                    LatLng((c as List<dynamic>)[1].toDouble(), c[0].toDouble()),
              )
              .toList();

          if (mounted) {
            setState(() => _routePoints = points);
            // On first fetch, fit both markers into view
            if (!_mapReady) _fitMapToBothPoints();
          }
        }
      }
    } catch (e) {
      debugPrint('OSRM route error: $e');
      // On failure just draw straight line
      if (_currentPosition != null && mounted) {
        setState(
          () => _routePoints = [
            LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
            _targetLatLng,
          ],
        );
      }
    } finally {
      _fetchingRoute = false;
    }
  }

  /// Animates the map camera so both user + target are visible.
  void _fitMapToBothPoints() {
    if (_currentPosition == null) return;
    final userPt = LatLng(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
    );

    // Calculate a centre between the two points
    final midLat = (userPt.latitude + widget.targetLat) / 2;
    final midLng = (userPt.longitude + widget.targetLng) / 2;
    final latDiff = (userPt.latitude - widget.targetLat).abs();
    final lngDiff = (userPt.longitude - widget.targetLng).abs();
    final maxDiff = math.max(latDiff, lngDiff);

    // Rough zoom: more diff → zoom out
    double zoom = 15;
    if (maxDiff > 0.5) {
      zoom = 10;
    } else if (maxDiff > 0.1) {
      zoom = 12;
    } else if (maxDiff > 0.02) {
      zoom = 14;
    }

    try {
      _mapController.move(LatLng(midLat, midLng), zoom);
    } catch (_) {}
    _mapReady = true;
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  String _formatDistance(double meters) {
    if (!meters.isFinite) return '—'; // guard against infinity / NaN
    return meters >= 1000
        ? '${(meters / 1000).toStringAsFixed(1)} km'
        : '${meters.round()} m';
  }

  /// Estimated walking time (avg 5 km/h)
  String _etaString(double meters) {
    if (meters == double.infinity) return '—';
    final minutes = (meters / 83.3).round(); // 83.3 m/min = 5 km/h
    if (minutes < 1) return '< 1 min';
    if (minutes < 60) return '$minutes min';
    return '${(minutes / 60).toStringAsFixed(1)} hr';
  }

  /// Compass bearing from user to target (0 = North)
  String _bearingLabel(double meters) {
    if (_currentPosition == null || meters == double.infinity) return '';
    final dLng = widget.targetLng - _currentPosition!.longitude;
    final dLat = widget.targetLat - _currentPosition!.latitude;
    final angle = math.atan2(dLng, dLat) * 180 / math.pi;
    final compass = (angle + 360) % 360;
    const dirs = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    return dirs[((compass + 22.5) / 45).floor() % 8];
  }

  void _setStatus(String msg, {required bool locked, required bool loading}) {
    if (!mounted) return;
    setState(() {
      _statusMessage = msg;
      _isLocked = locked;
      _isLoading = loading;
    });
  }

  // ── Quest completion ───────────────────────────────────────────────────────

  Future<void> _completeQuest() async {
    if (_isLocked || _isCompleting) return;
    setState(() => _isCompleting = true);

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() => _isCompleting = false);
      return;
    }

    try {
      final userRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid);
      final questRef = userRef.collection('quests').doc(widget.questId);

      String? tierUpMsg;

      await FirebaseFirestore.instance.runTransaction((txn) async {
        final userSnap = await txn.get(userRef);
        final questSnap = await txn.get(questRef);
        if ((questSnap.data()?['status'] as String?) == 'completed') return;

        final currentXp = (userSnap.data()?['xp'] as num?)?.toInt() ?? 0;
        final newXp = currentXp + widget.xpReward;
        final newLevel = XpUtils.currentLevel(newXp);
        tierUpMsg = XpUtils.checkTierUp(currentXp, newXp);

        txn.update(userRef, {'xp': newXp, 'level': newLevel});
        txn.update(questRef, {
          'status': 'completed',
          'completedAt': FieldValue.serverTimestamp(),
        });
      });

      await ActivityService.logQuestOutcome(
        questId: widget.questId,
        title: widget.questTitle,
        type: 'MOVEMENT',
        success: true,
        xp: widget.xpReward,
      );

      if (!mounted) return;

      if (tierUpMsg != null) {
        showDialog(
          context: context,
          builder: (_) => AlertDialog(
            backgroundColor: const Color(0xFF111116),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: Colors.cyanAccent),
            ),
            title: const Text(
              "TIER UPGRADE",
              style: TextStyle(
                color: Colors.cyanAccent,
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
                  Navigator.pop(context);
                  _showMissionAccomplishedDialog();
                },
                child: const Text(
                  "ACCESS NEW TIER",
                  style: TextStyle(
                    color: Colors.cyanAccent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      } else {
        _showMissionAccomplishedDialog();
      }
    } catch (e) {
      debugPrint('Quest completion error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error completing quest: $e'),
            backgroundColor: dangerRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isCompleting = false);
    }
  }

  void _showMissionAccomplishedDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: surfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          '🏆 MISSION ACCOMPLISHED',
          style: GoogleFonts.orbitron(
            color: neonGreen,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.verified, color: neonGreen, size: 60),
            const SizedBox(height: 16),
            Text(
              '+${widget.xpReward} XP AWARDED',
              style: GoogleFonts.orbitron(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Objective complete. XP has been credited to your profile.',
              style: TextStyle(color: Colors.white54, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: neonPurple,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              Navigator.pop(context); // Pop dialog
              Navigator.pop(context, true); // Pop screen with success flag
            },
            child: const Text(
              'RETURN TO BASE',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgColor,
      body: Stack(
        children: [
          // Full-screen dark grid background
          Positioned.fill(child: CustomPaint(painter: _GridPainter())),

          SafeArea(
            child: Column(
              children: [
                // ── Active Mission Neon Header ───────────────────────────
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: neonPurple.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: neonPurple.withValues(alpha: 0.3)),
                      boxShadow: [
                        BoxShadow(
                          color: neonPurple.withValues(alpha: 0.2),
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
                            color: neonPurple,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.questTitle.toUpperCase(),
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
                _buildTopBar(),

                // ── Map fills remaining space ──
                Expanded(child: _buildLiveMap()),

                // ── Navigation info panel ──
                _buildNavPanel(),

                // ── Buttons ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                  child: _buildCompleteButton(),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                  child: _buildAbandonButton(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Top Bar ────────────────────────────────────────────────────────────────

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(LucideIcons.arrowLeft, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'MOVEMENT QUEST',
                  style: GoogleFonts.orbitron(
                    color: neonPurple,
                    fontSize: 10,
                    letterSpacing: 2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Navigation Protocol',
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          // Range badge
          AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: (_isLocked ? dangerRed : neonGreen).withValues(
                alpha: 0.12,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: (_isLocked ? dangerRed : neonGreen).withValues(
                  alpha: 0.5,
                ),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: _isLocked ? dangerRed : neonGreen,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  _isLocked ? 'OUT OF RANGE' : 'IN RANGE',
                  style: GoogleFonts.orbitron(
                    color: _isLocked ? dangerRed : neonGreen,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Live Map ───────────────────────────────────────────────────────────────

  Widget _buildLiveMap() {
    final userPos = _currentPosition != null
        ? LatLng(_currentPosition!.latitude, _currentPosition!.longitude)
        : _targetLatLng;

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: userPos,
            initialZoom: 15.0,
            onMapReady: () {
              _mapReady = true;
              if (_currentPosition != null) _fitMapToBothPoints();
            },
          ),
          children: [
            // ── Dark map tiles ─────────────────────────────────────────
            TileLayer(
              urlTemplate:
                  'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png',
              subdomains: const ['a', 'b', 'c', 'd'],
              userAgentPackageName: 'com.example.quest_lift',
            ),

            // ── Route layers ────────────────────────────────────────────────
            // Only shown when user is OUT OF RANGE and position is known.
            //
            // Layer 1: dashed straight line — appears IMMEDIATELY while OSRM
            //           route is still loading (gives instant visual feedback)
            if (_isLocked && _straightLine.length == 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: _straightLine,
                    strokeWidth: 2.0,
                    color: Colors.white.withValues(alpha: 0.20),
                    pattern: StrokePattern.dashed(segments: [10, 7]),
                  ),
                ],
              ),

            // Layer 2: real walking route from OSRM (streets/footpaths)
            //           replaces the dashed line once available
            if (_isLocked && _routePoints.isNotEmpty)
              PolylineLayer(
                polylines: [
                  // Glow shadow
                  Polyline(
                    points: _routePoints,
                    strokeWidth: 9.0,
                    color: neonPurple.withValues(alpha: 0.22),
                  ),
                  // Main route line
                  Polyline(
                    points: _routePoints,
                    strokeWidth: 4.5,
                    color: neonPurple.withValues(alpha: 0.95),
                  ),
                ],
              ),

            // ── Geofence ring around destination (20 m) ─────────────────
            CircleLayer(
              circles: [
                CircleMarker(
                  point: _targetLatLng,
                  radius: _geofenceRadius,
                  color: (_isLocked ? dangerRed : neonGreen).withValues(
                    alpha: 0.14,
                  ),
                  borderColor: (_isLocked ? dangerRed : neonGreen).withValues(
                    alpha: 0.65,
                  ),
                  borderStrokeWidth: 2.0,
                  useRadiusInMeter: true,
                ),
              ],
            ),

            // ── Markers ─────────────────────────────────────────────────
            MarkerLayer(
              markers: [
                // Destination pin
                Marker(
                  point: _targetLatLng,
                  width: 44,
                  height: 54,
                  child: Column(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: dangerRed,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: dangerRed.withValues(alpha: 0.6),
                              blurRadius: 12,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.flag,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                      Container(width: 3, height: 14, color: dangerRed),
                    ],
                  ),
                ),

                // User position — pulsing blue dot
                if (_currentPosition != null)
                  Marker(
                    point: userPos,
                    width: 50,
                    height: 50,
                    child: AnimatedBuilder(
                      animation: _pulseAnim,
                      builder: (_, __) => Stack(
                        alignment: Alignment.center,
                        children: [
                          // Pulse ring
                          Container(
                            width: 44 * _pulseAnim.value,
                            height: 44 * _pulseAnim.value,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: neonBlue.withValues(
                                alpha: 0.25 * (1.0 - _pulseAnim.value + 0.6),
                              ),
                            ),
                          ),
                          // Core dot
                          Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: neonBlue,
                              border: Border.all(
                                color: Colors.white,
                                width: 2.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: neonBlue.withValues(alpha: 0.7),
                                  blurRadius: 8,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),

        // ── "Re-centre" FAB ─────────────────────────────────────────────
        Positioned(
          top: 12,
          right: 12,
          child: Column(
            children: [
              _mapFab(
                icon: Icons.center_focus_strong,
                tooltip: 'Show both points',
                onTap: _fitMapToBothPoints,
              ),
              const SizedBox(height: 8),
              _mapFab(
                icon: Icons.my_location,
                tooltip: 'My location',
                onTap: () {
                  if (_currentPosition != null) {
                    _mapController.move(userPos, 16.0);
                  }
                },
              ),
            ],
          ),
        ),

        // ── Route loading indicator ─────────────────────────────────────
        if (_fetchingRoute)
          Positioned(
            top: 12,
            left: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.purpleAccent,
                    ),
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Calculating route…',
                    style: TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _mapFab({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Tooltip(
        message: tooltip,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: surfaceColor.withValues(alpha: 0.92),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.5),
                blurRadius: 8,
              ),
            ],
          ),
          child: Icon(icon, color: Colors.white70, size: 20),
        ),
      ),
    );
  }

  // ── Navigation Panel (Google-Maps-style bottom info strip) ────────────────

  Widget _buildNavPanel() {
    final distStr = _isLoading ? '…' : _formatDistance(_distanceMeters);
    final etaStr = _isLoading ? '…' : _etaString(_distanceMeters);
    final bearing = _bearingLabel(_distanceMeters);
    final isSuccess = !_isLocked && !_isLoading;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isSuccess
              ? neonGreen.withValues(alpha: 0.45)
              : neonPurple.withValues(alpha: 0.2),
        ),
        boxShadow: [
          BoxShadow(
            color: (isSuccess ? neonGreen : neonPurple).withValues(alpha: 0.12),
            blurRadius: 16,
          ),
        ],
      ),
      child: _permissionDenied
          // ── PERMISSION DENIED ─────────────────────────────────────────────
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      LucideIcons.shieldAlert,
                      color: dangerRed,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _statusMessage,
                        style: const TextStyle(
                          color: dangerRed,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: neonPurple,
                          side: BorderSide(
                            color: neonPurple.withValues(alpha: 0.5),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(LucideIcons.refreshCw, size: 14),
                        label: const Text(
                          'Retry',
                          style: TextStyle(fontSize: 12),
                        ),
                        onPressed: () {
                          setState(() {
                            _permissionDenied = false;
                            _isLoading = true;
                          });
                          _startLocationMonitoring();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white54,
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.15),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(LucideIcons.settings, size: 14),
                        label: const Text(
                          'Settings',
                          style: TextStyle(fontSize: 12),
                        ),
                        onPressed: openAppSettings,
                      ),
                    ),
                  ],
                ),
              ],
            )
          : isSuccess
          // ── IN RANGE ──────────────────────────────────────────────────
          ? Row(
              children: [
                const Icon(LucideIcons.checkCircle, color: neonGreen, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '✅ You have reached the objective! Tap COMPLETE below.',
                    style: TextStyle(
                      color: neonGreen.withValues(alpha: 0.9),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            )
          // ── NAVIGATING ────────────────────────────────────────────────
          : Row(
              children: [
                // Distance column
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'DISTANCE',
                        style: TextStyle(
                          color: Colors.white38,
                          fontSize: 9,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        distStr,
                        style: GoogleFonts.orbitron(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                // Divider
                Container(width: 1, height: 40, color: Colors.white12),
                const SizedBox(width: 16),
                // ETA column
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'WALKING ETA',
                        style: TextStyle(
                          color: Colors.white38,
                          fontSize: 9,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        etaStr,
                        style: GoogleFonts.orbitron(
                          color: neonPurple,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                // Divider
                Container(width: 1, height: 40, color: Colors.white12),
                const SizedBox(width: 16),
                // Bearing compass
                Column(
                  children: [
                    Icon(Icons.navigation, color: neonPurple, size: 22),
                    const SizedBox(height: 2),
                    Text(
                      bearing,
                      style: GoogleFonts.orbitron(
                        color: Colors.white70,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  // ── Complete Button ────────────────────────────────────────────────────────

  Widget _buildCompleteButton() {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: _isLocked ? surfaceColor : neonPurple,
          foregroundColor: _isLocked
              ? Colors.white.withValues(alpha: 0.2)
              : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: _isLocked
                  ? Colors.white.withValues(alpha: 0.05)
                  : neonPurple,
            ),
          ),
          elevation: _isLocked ? 0 : 8,
          shadowColor: neonPurple.withValues(alpha: 0.5),
        ),
        onPressed: (_isLocked || _isCompleting) ? null : _completeQuest,
        child: _isCompleting
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(LucideIcons.checkCircle, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'COMPLETE QUEST  (+${widget.xpReward} XP)',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  // ── Abandon Button ─────────────────────────────────────────────────────────

  Widget _buildAbandonButton() {
    return SizedBox(
      width: double.infinity,
      height: 44,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: dangerRed,
          side: BorderSide(color: dangerRed.withValues(alpha: 0.3)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: () => Navigator.pop(context),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(LucideIcons.xSquare, size: 18),
            const SizedBox(width: 8),
            Text(
              'ABANDON MISSION',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Background grid painter ───────────────────────────────────────────────────

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.025)
      ..strokeWidth = 1;
    for (double i = 0; i < size.width; i += 30) {
      canvas.drawLine(Offset(i, 0), Offset(i, size.height), paint);
    }
    for (double j = 0; j < size.height; j += 30) {
      canvas.drawLine(Offset(0, j), Offset(size.width, j), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
