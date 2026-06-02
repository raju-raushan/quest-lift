import 'dart:async';
import 'dart:convert';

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
import 'package:quest_lift/services/alarm_service.dart';
import 'package:quest_lift/widgets/base_scaffold.dart';
import 'package:quest_lift/widgets/shimmer_skeleton.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  ADD QUEST SCREEN  — Full Productivity RPG quest creator
//
//  Features:
//    • Quest types: FOCUS | MOVEMENT | STUDY | REST | LEETCODE
//    • Duration slider (5 – 180 min)
//    • Geo-Link: tap on map to pin target coordinates
//    • LeetCode Sync: URL + Difficulty (Easy 100 / Medium 250 / Hard 600 XP)
//    • Temporal Loop (recurring quest)
//    • Dynamic XP preview
// ─────────────────────────────────────────────────────────────────────────────

class AddQuestScreen extends StatefulWidget {
  // const AddQuestScreen({super.key});
  final String? editQuestId;

  const AddQuestScreen({super.key, this.editQuestId});

  @override
  State<AddQuestScreen> createState() => _AddQuestScreenState();
}

class _AddQuestScreenState extends State<AddQuestScreen> {
  // ── Theme ──────────────────────────────────────────────────────────────────
  static const accent = Color(0xFF8B5CF6);
  static const blueAccent = Color(0xFF3B82F6);
  static const bg = Color(0xFF0B0616);
  static const cardBg = Color(0xFF1A1230);
  static const dangerRed = Color(0xFFEF4444);
  static const greenXp = Color(0xFF22C55E);
  static const bgColor = bg; // Added for BaseScaffold

  // ── Controllers ────────────────────────────────────────────────────────────
  final _nameController = TextEditingController();
  final _objectiveController = TextEditingController();
  final _leetcodeController = TextEditingController();
  final _videoUrlController = TextEditingController();

  // ── Quest config ───────────────────────────────────────────────────────────
  String _selectedType = 'FOCUS';
  int _durationMinutes = 25;
  bool _geoLink = false;
  bool _temporalLoop = false;
  DateTime? _deadline;
  int _reminderMinutes = 10;

  // ── LeetCode config ────────────────────────────────────────────────────────
  String _leetcodeDifficulty = 'Easy';
  static const Map<String, int> _difficultyXp = {
    'Easy': 100,
    'Medium': 250,
    'Hard': 600,
  };

  // ── Geo-Link (pinned location) ─────────────────────────────────────────────
  LatLng _pinnedLocation = const LatLng(22.7196, 75.8577);
  bool _locationPinned = false;
  bool _gettingLocation = false;

  final MapController _mapController = MapController();

  // ── Place name search (Nominatim / OpenStreetMap) ──────────────────────────
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _searchResults = [];
  bool _isSearching = false;
  bool _searchRan = false; // true after at least one search completed
  Timer? _searchDebounce;

  // ── Edit State ─────────────────────────────────────────────────────────────
  bool _isAiQuest = false;
  bool _isLoadingEditData = false;

  // ── Computed XP ────────────────────────────────────────────────────────────
  int get _effectiveXp {
    if (_selectedType == 'LEETCODE') {
      return _difficultyXp[_leetcodeDifficulty] ?? 100;
    }
    return _calculateAutoXp(_durationMinutes);
  }

  int _calculateAutoXp(int mins) {
    if (mins < 10) return 10;
    if (mins >= 30 && mins <= 50) return 50;
    if (mins >= 90 && mins <= 120) return 150;
    if (mins >= 150) return 250;

    // Fallbacks for gaps
    if (mins < 30) return 25;
    if (mins < 90) return 100;
    if (mins < 150) return 200;
    return 250;
  }

  @override
  void initState() {
    super.initState();
    if (widget.editQuestId != null) {
      _loadQuestData();
    }
  }

  Future<void> _loadQuestData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() => _isLoadingEditData = true);

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('quests')
          .doc(widget.editQuestId)
          .get();

      if (doc.exists && mounted) {
        final d = doc.data()!;

        // Security check: Global (Admin assigned) quests cannot be edited by user
        if (d['isGlobal'] == true) {
          Navigator.pop(context);
          _snack(
            '🛡 Admin Protocol: Assigned quests are read-only.',
            dangerRed,
          );
          return;
        }

        setState(() {
          _nameController.text = d['title'] ?? '';
          _selectedType = d['type'] ?? 'FOCUS';
          _objectiveController.text = d['objective'] ?? '';
          _durationMinutes = (d['durationMinutes'] as num?)?.toInt() ?? 25;
          _geoLink = d['isGeoLinked'] == true;
          _temporalLoop = d['isRecurring'] == true;
          if (d['deadline'] != null) {
            _deadline = (d['deadline'] as Timestamp).toDate();
          }
          _reminderMinutes = d['reminderMinutes'] as int? ?? 10;
          _videoUrlController.text = d['videoUrl'] ?? '';
          _leetcodeController.text = d['leetcodeUrl'] ?? '';
          _leetcodeDifficulty = d['leetcodeDifficulty'] ?? 'Easy';
          _isAiQuest = d['isSystemGenerated'] == true;

          if (_geoLink && d['geoLat'] != null) {
            _pinnedLocation = LatLng(d['geoLat'], d['geoLng']);
            _locationPinned = true;
          }
        });
      }
    } catch (e) {
      debugPrint('Load Error: $e');
    } finally {
      if (mounted) setState(() => _isLoadingEditData = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _objectiveController.dispose();
    _leetcodeController.dispose();
    _videoUrlController.dispose();
    _searchController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  // ── Create Quest ───────────────────────────────────────────────────────────

  Future<void> _saveQuest() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null || _nameController.text.trim().isEmpty) {
      _snack('Mission name is required, Operator.', dangerRed);
      return;
    }

    if (_deadline == null) {
      _snack('Temporal deadline required for quests.', dangerRed);
      return;
    }

    // Validate LeetCode URL
    if (_selectedType == 'LEETCODE') {
      final url = _leetcodeController.text.trim();
      if (url.isEmpty || !url.contains('leetcode.com')) {
        _snack('Enter a valid LeetCode problem URL.', dangerRed);
        return;
      }
    }

    try {
      // Fetch user's orgName if possible to associate it with the quest for admin analytics
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final orgName = userDoc.data()?['orgName'];

      final Map<String, dynamic> data = {
        'title': _nameController.text.trim(),
        'type': _selectedType,
        'xp': _effectiveXp,
        'objective': _objectiveController.text.trim(),
        'durationMinutes': _durationMinutes,
        'isGeoLinked': _geoLink,
        'isRecurring': _temporalLoop,
        'status': 'active',
        'category': _selectedType == 'SELF' ? 'Self' : 'General',
        'deadline': _deadline != null ? Timestamp.fromDate(_deadline!) : null,
        'reminderMinutes': _reminderMinutes,
        'orgName': ?orgName,
      };

      if (widget.editQuestId == null) {
        data['createdAt'] = FieldValue.serverTimestamp();
      }

      // Geo coordinates
      if (_geoLink && _locationPinned) {
        data['geoLat'] = _pinnedLocation.latitude;
        data['geoLng'] = _pinnedLocation.longitude;
      }

      // LeetCode specific fields
      if (_selectedType == 'LEETCODE') {
        data['leetcodeUrl'] = _leetcodeController.text.trim();
        data['leetcodeDifficulty'] = _leetcodeDifficulty;
      }

      // YouTube video URL
      final videoUrl = _videoUrlController.text.trim();
      if (videoUrl.isNotEmpty &&
          (_selectedType == 'FOCUS' || _selectedType == 'STUDY')) {
        data['videoUrl'] = videoUrl;
      } else if (widget.editQuestId != null) {
        // Only use FieldValue.delete() when updating an existing quest
        data['videoUrl'] = FieldValue.delete();
      }

      final coll = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('quests');

      if (widget.editQuestId != null) {
        await coll.doc(widget.editQuestId).update(data);
        if (_deadline != null) {
          await AlarmService.scheduleQuestAlarm(
            widget.editQuestId.hashCode, 
            _deadline!, 
            _nameController.text.trim(),
            reminderMinutes: _reminderMinutes
          );
        }
      } else {
        final docRef = await coll.add(data);
        if (_deadline != null) {
          await AlarmService.scheduleQuestAlarm(
            docRef.id.hashCode, 
            _deadline!, 
            _nameController.text.trim(),
            reminderMinutes: _reminderMinutes
          );
        }
      }

      // Continuity Calendar (only on new)
      if (widget.editQuestId == null) {
        final now = DateTime.now();
        final dateId =
            '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('activity')
            .doc(dateId)
            .set({
              'lastActivity': FieldValue.serverTimestamp(),
              'status': 'deployed',
            }, SetOptions(merge: true));
      }

      if (mounted) {
        Navigator.pop(context, true);
        _snack(
          widget.editQuestId != null
              ? 'Quest Updated! 🛠️'
              : 'Quest Synced Successfully! ✅',
          greenXp,
        );
      }
    } catch (e) {
      debugPrint('Sync Error: $e');
      _snack('Failed to save quest: $e', dangerRed);
    }
  }

  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(color: Colors.white)),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return BaseScaffold(
      backgroundColor: bgColor,
      showAiFab: false,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.editQuestId != null ? 'EDIT QUEST' : 'ADD QUEST',
              style: GoogleFonts.orbitron(
                fontSize: 18,
                color: Colors.white,
                letterSpacing: 1.5,
              ),
            ),
            Text(
              widget.editQuestId != null
                  ? 'MODIFYING ENCRYPTED MISSION'
                  : 'INITIATE PROTOCOL V3.0.0',
              style: TextStyle(
                fontSize: 10,
                color: accent.withValues(alpha: 0.7),
                letterSpacing: 1,
              ),
            ),
          ],
        ),
      ),
      body: _isLoadingEditData
          ? const Center(child: Padding(
              padding: EdgeInsets.all(20),
              child: SecurityProtocolSkeleton(),
            ))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Quest Name ─────────────────────────────────────────────
                  _buildInputField(
                    'QUEST NAME *',
                    'ENTER MISSION CODENAME...',
                    LucideIcons.layout,
                    _nameController,
                    enabled: !_isAiQuest,
                  ),
                  const SizedBox(height: 20),

                  // ── Quest Type ─────────────────────────────────────────────
                  _buildTypeDropdown(),
                  const SizedBox(height: 20),

                  // ── Deadline ────────────────────────────────────
                  _buildDeadlineField(),
                  const SizedBox(height: 20),

                  // ── Duration (hidden for LEETCODE) ─────────────────────────
                  if (_selectedType != 'LEETCODE') ...[
                    _buildDurationField(),
                    const SizedBox(height: 20),
                  ],

                  // ── LeetCode Section (only for LEETCODE type) ──────────────
                  if (_selectedType == 'LEETCODE') ...[
                    _buildLeetCodeSection(),
                    const SizedBox(height: 20),
                  ],

                  // ── Objectives ─────────────────────────────────────────────
                  _buildInputField(
                    'OBJECTIVES & INTEL',
                    'DESCRIBE TACTICAL OBJECTIVES...',
                    null,
                    _objectiveController,
                    maxLines: 4,
                    enabled: !_isAiQuest,
                  ),
                  const SizedBox(height: 24),

                  // ── YouTube Study Link (FOCUS / STUDY only) ────────────────
                  if (_selectedType == 'FOCUS' || _selectedType == 'STUDY') ...[
                    _buildVideoUrlField(),
                    const SizedBox(height: 20),
                  ],

                  // ── XP Reward (Auto-Calculated) ──────────────────────────
                  if (_selectedType != 'LEETCODE') ...[
                    Text(
                      'XP REWARD (AUTO-CALCULATED)',
                      style: GoogleFonts.orbitron(
                        color: Colors.white54,
                        fontSize: 11,
                        letterSpacing: 1.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildReadOnlyXp(),
                    const SizedBox(height: 24),
                  ],

                  // ── Geo-Link ───────────────────────────────────────────────
                  _buildGeoLink(),
                  const SizedBox(height: 20),

                  // ── Temporal Loop ──────────────────────────────────────────
                  _buildTemporalLoop(),
                  const SizedBox(height: 40),

                  // ── Reward Preview ─────────────────────────────────────────
                  _buildRewardPreview(),
                  const SizedBox(height: 20),

                  // ── Create Button ──────────────────────────────────────────
                  _buildCreateButton(),
                  const SizedBox(height: 60),
                ],
              ),
            ),
    );
  }

  // ── Section Builders ───────────────────────────────────────────────────────

  Widget _buildInputField(
    String label,
    String hint,
    IconData? icon,
    TextEditingController controller, {
    int maxLines = 1,
    bool enabled = true,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 11,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: controller,
          maxLines: maxLines,
          enabled: enabled,
          style: TextStyle(color: enabled ? Colors.white : Colors.white38),
          decoration: InputDecoration(
            prefixIcon: icon != null
                ? Icon(icon, color: enabled ? accent : Colors.white24, size: 20)
                : null,
            hintText: hint,
            hintStyle: const TextStyle(color: Colors.white24, fontSize: 14),
            filled: true,
            fillColor: cardBg,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTypeDropdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'QUEST TYPE',
          style: TextStyle(
            color: Colors.white54,
            fontSize: 11,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
          ),
          child: DropdownButton<String>(
            value: _selectedType,
            isExpanded: true,
            dropdownColor: cardBg,
            underline: const SizedBox(),
            icon: Icon(
              Icons.keyboard_arrow_down,
              color: !_isAiQuest ? Colors.white38 : Colors.transparent,
            ),
            items: ['FOCUS', 'MOVEMENT', 'STUDY', 'REST', 'LEETCODE', 'SELF']
                .map(
                  (e) => DropdownMenuItem(
                    value: e,
                    child: Row(
                      children: [
                        Icon(
                          _typeIcon(e),
                          color: !_isAiQuest ? _typeColor(e) : Colors.white24,
                          size: 16,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          e,
                          style: TextStyle(
                            color: !_isAiQuest ? Colors.white : Colors.white24,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
            onChanged: _isAiQuest
                ? null
                : (v) {
                    if (v == null) return;
                    setState(() {
                      _selectedType = v;
                    });
                  },
          ),
        ),
      ],
    );
  }

  Widget _buildDurationField() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'DURATION',
            style: TextStyle(color: Colors.white54, fontSize: 11),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(LucideIcons.timer, color: accent, size: 18),
              const SizedBox(width: 8),
              Text(
                '$_durationMinutes',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                'MINUTES',
                style: GoogleFonts.orbitron(
                  color: Colors.white38,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          Slider(
            value: _durationMinutes.toDouble(),
            min: 5,
            max: 180,
            divisions: (180 - 5) ~/ 5,
            activeColor: !_isAiQuest ? accent : Colors.white24,
            inactiveColor: Colors.white10,
            onChanged: _isAiQuest
                ? null
                : (v) => setState(() => _durationMinutes = v.round()),
          ),
        ],
      ),
    );
  }

  // ── LeetCode Section ───────────────────────────────────────────────────────

  Widget _buildLeetCodeSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFF97316).withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF97316).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  LucideIcons.code2,
                  color: Color(0xFFF97316),
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LEETCODE SYNC',
                    style: GoogleFonts.orbitron(
                      color: const Color(0xFFF97316),
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      letterSpacing: 1,
                    ),
                  ),
                  const Text(
                    'Solve. Track. Level Up.',
                    style: TextStyle(color: Colors.white38, fontSize: 10),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // URL field
          const Text(
            'PROBLEM URL',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 11,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _leetcodeController,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              prefixIcon: Icon(
                LucideIcons.link,
                color: !_isAiQuest ? const Color(0xFFF97316) : Colors.white24,
                size: 18,
              ),
              enabled: !_isAiQuest,
              hintText: 'https://leetcode.com/problems/two-sum/',
              hintStyle: const TextStyle(color: Colors.white24, fontSize: 12),
              filled: true,
              fillColor: bg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Difficulty selector
          const Text(
            'DIFFICULTY',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 11,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: ['Easy', 'Medium', 'Hard'].map((diff) {
              final isSelected = _leetcodeDifficulty == diff;
              final xp = _difficultyXp[diff]!;
              final color = diff == 'Easy'
                  ? greenXp
                  : diff == 'Medium'
                  ? const Color(0xFFF97316)
                  : dangerRed;
              return Expanded(
                child: GestureDetector(
                  onTap: _isAiQuest
                      ? null
                      : () => setState(() {
                          _leetcodeDifficulty = diff;
                        }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: EdgeInsets.only(right: diff != 'Hard' ? 8 : 0),
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? color.withValues(alpha: _isAiQuest ? 0.05 : 0.2)
                          : bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? (_isAiQuest
                                  ? color.withValues(alpha: 0.3)
                                  : color)
                            : Colors.white.withValues(alpha: 0.1),
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          diff,
                          style: TextStyle(
                            color: isSelected
                                ? (_isAiQuest
                                      ? color.withValues(alpha: 0.5)
                                      : color)
                                : Colors.white54,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '+$xp XP',
                          style: TextStyle(
                            color: isSelected
                                ? (_isAiQuest
                                      ? color.withValues(alpha: 0.3)
                                      : color)
                                : Colors.white24,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ── Risk Assessment ────────────────────────────────────────────────────────

  Widget _buildDeadlineField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'QUEST DEADLINE',
          style: TextStyle(
            color: Colors.white54,
            fontSize: 11,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            // DATE PICKER
            Expanded(
              child: GestureDetector(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _deadline ?? DateTime.now(),
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                    builder: (context, child) {
                      return Theme(
                        data: Theme.of(context).copyWith(
                          colorScheme: const ColorScheme.dark(
                            primary: accent,
                            onPrimary: Colors.black,
                            surface: bgColor,
                            onSurface: Colors.white,
                          ), dialogTheme: DialogThemeData(backgroundColor: bg),
                        ),
                        child: child!,
                      );
                    },
                  );
                  if (picked != null) {
                    setState(() {
                      _deadline = DateTime(
                        picked.year,
                        picked.month,
                        picked.day,
                        _deadline?.hour ?? 23,
                        _deadline?.minute ?? 59,
                      );
                    });
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today, color: accent, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _deadline == null
                              ? 'DATE'
                              : '${_deadline!.day.toString().padLeft(2, '0')}/${_deadline!.month.toString().padLeft(2, '0')}/${_deadline!.year}',
                          style: TextStyle(
                            color: _deadline == null
                                ? Colors.white24
                                : Colors.white,
                            fontSize: 13,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            // TIME PICKER
            Expanded(
              child: GestureDetector(
                onTap: () async {
                  if (_deadline == null) {
                    _snack('Please select a Date first', Colors.orangeAccent);
                    return;
                  }
                  final timePicked = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(
                      hour: _deadline!.hour,
                      minute: _deadline!.minute,
                    ),
                    builder: (context, child) {
                      return Theme(
                        data: Theme.of(context).copyWith(
                          colorScheme: const ColorScheme.dark(
                            primary: accent,
                            onPrimary: Colors.black,
                            surface: bgColor,
                            onSurface: Colors.white,
                          ), dialogTheme: DialogThemeData(backgroundColor: bg),
                        ),
                        child: child!,
                      );
                    },
                  );
                  if (timePicked != null) {
                    setState(() {
                      _deadline = DateTime(
                        _deadline!.year,
                        _deadline!.month,
                        _deadline!.day,
                        timePicked.hour,
                        timePicked.minute,
                      );
                    });
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.access_time, color: accent, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _deadline == null
                              ? 'TIME'
                              : '${_deadline!.hour.toString().padLeft(2, '0')}:${_deadline!.minute.toString().padLeft(2, '0')}',
                          style: TextStyle(
                            color: _deadline == null
                                ? Colors.white24
                                : Colors.white,
                            fontSize: 13,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const Text(
          'REMINDER',
          style: TextStyle(
            color: Colors.white54,
            fontSize: 11,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
          ),
          child: DropdownButton<int>(
            value: _reminderMinutes,
            isExpanded: true,
            dropdownColor: cardBg,
            underline: const SizedBox(),
            items: [0, 5, 10, 15, 30, 60]
                .map(
                  (val) => DropdownMenuItem<int>(
                    value: val,
                    child: Text(
                      val == 0 ? 'Wait until exact time (0m)' : '$val minutes before',
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) {
                setState(() => _reminderMinutes = v);
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _buildReadOnlyXp() {
    final xp = _calculateAutoXp(_durationMinutes);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: const [
              Icon(Icons.flash_on, color: accent, size: 20),
              SizedBox(width: 10),
              Text(
                'EXPERIENCE REWARD',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
          Text(
            '+$xp XP',
            style: GoogleFonts.orbitron(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  // ── Geo-Link: GPS button + place-name search + tap-to-pin ───────────────

  /// Called when the Geo-Link toggle is switched ON/OFF.
  /// On first enable: requests location permission immediately so the user
  /// doesn't get surprised later when pressing "Use My Location".
  Future<void> _enableGeoLink(bool enable) async {
    if (!enable) {
      setState(() => _geoLink = false);
      return;
    }

    // Request fine location permission when user turns on the toggle
    final status = await Permission.locationWhenInUse.request();

    if (!mounted) return;

    if (status.isPermanentlyDenied) {
      _snack(
        'Location permission permanently denied. Open Settings to allow it.',
        dangerRed,
      );
      // Still let them use the search/tap-to-pin even without GPS
      openAppSettings();
      setState(() => _geoLink = true);
      return;
    }

    if (status.isDenied) {
      _snack(
        'Location permission denied — you can still search by place name or tap the map.',
        const Color(0xFFF59E0B), // amber warning, non-blocking
      );
    }

    setState(() => _geoLink = true);
  }

  /// Requests location permission and fetches the device's current GPS fix.
  Future<void> _fetchCurrentLocation() async {
    setState(() => _gettingLocation = true);

    try {
      // 1. Check & request permission
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.deniedForever ||
          perm == LocationPermission.denied) {
        _snack('Location permission denied. Enable it in Settings.', dangerRed);
        return;
      }

      // 2. Check GPS service
      if (!await Geolocator.isLocationServiceEnabled()) {
        _snack('GPS is off. Please enable Location Services.', dangerRed);
        return;
      }

      // 3. Get position
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      _applyPin(LatLng(pos.latitude, pos.longitude), source: 'gps');
    } catch (e) {
      _snack('Could not get location: $e', dangerRed);
    } finally {
      if (mounted) setState(() => _gettingLocation = false);
    }
  }

  /// Central method: sets the pinned location, syncs text fields & map.
  void _applyPin(LatLng loc, {required String source}) {
    final lat = double.parse(loc.latitude.toStringAsFixed(6));
    final lng = double.parse(loc.longitude.toStringAsFixed(6));
    final snapped = LatLng(lat, lng);

    setState(() {
      _pinnedLocation = snapped;
      _locationPinned = true;
      // When GPS or tap: clear the search field so it doesn't show stale text
      if (source != 'search') {
        _searchController.clear();
        _searchResults = [];
      }
    });

    // Animate map to the new pin
    try {
      _mapController.move(snapped, 15.0);
    } catch (_) {}
  }

  /// Debounced Nominatim place-name search.
  void _onSearchChanged(String query) {
    _searchDebounce?.cancel();
    if (query.trim().length < 3) {
      setState(() => _searchResults = []);
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 600), () {
      _searchPlaces(query.trim());
    });
  }

  Future<void> _searchPlaces(String query) async {
    setState(() {
      _isSearching = true;
      _searchRan = false;
    });
    try {
      // Photon (komoot.io) — free, no API key, OSM data, permissive User-Agent
      final uri = Uri.https('photon.komoot.io', '/api/', {
        'q': query,
        'limit': '6',
        'lang': 'en',
      });
      final response = await http
          .get(uri, headers: {'User-Agent': 'QuestLift-App/1.0'})
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final Map<String, dynamic> json_ = json.decode(response.body);
        final features = (json_['features'] as List<dynamic>? ?? []);
        if (mounted) {
          setState(() {
            _searchResults = features.cast<Map<String, dynamic>>().toList();
            _searchRan = true;
          });
        }
      } else {
        if (mounted) {
          _snack(
            'Search failed (HTTP ${response.statusCode}). Try again.',
            dangerRed,
          );
        }
      }
    } catch (e) {
      debugPrint('Photon search error: $e');
      if (mounted) {
        _snack('Search error: check your internet connection.', dangerRed);
      }
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  /// Selects a Photon GeoJSON Feature, pins the map, clears the dropdown.
  void _selectPlace(Map<String, dynamic> feature) {
    // Photon returns GeoJSON: geometry.coordinates = [lng, lat]
    final coords = (feature['geometry']?['coordinates'] as List<dynamic>?);
    if (coords == null || coords.length < 2) return;
    final lng = double.tryParse(coords[0].toString());
    final lat = double.tryParse(coords[1].toString());
    if (lat == null || lng == null) return;

    // Build a human-readable name from properties
    final props = feature['properties'] as Map<String, dynamic>? ?? {};
    final name = props['name']?.toString() ?? '';
    final city = props['city']?.toString() ?? props['town']?.toString() ?? '';
    final country = props['country']?.toString() ?? '';
    final shortName = [
      if (name.isNotEmpty) name,
      if (city.isNotEmpty && city != name) city,
    ].join(', ');
    final displayName = shortName.isNotEmpty ? shortName : country;

    setState(() {
      _searchController.text = displayName;
      _searchResults = [];
      _searchRan = false;
    });
    _applyPin(LatLng(lat, lng), source: 'search');
  }

  Widget _buildGeoLink() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _geoLink
              ? blueAccent.withValues(alpha: 0.4)
              : Colors.transparent,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: blueAccent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  LucideIcons.mapPin,
                  color: blueAccent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'GEO-LINK PROTOCOL',
                      style: GoogleFonts.orbitron(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                    Text(
                      'Lock quest to a location',
                      style: TextStyle(color: Colors.white38, fontSize: 10),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _geoLink,
                onChanged: _isAiQuest ? null : (v) => _enableGeoLink(v),
                activeThumbColor: blueAccent,
              ),
            ],
          ),
          if (_geoLink) ...[
            const SizedBox(height: 20),
            // Search field
            if (!_isAiQuest) ...[
              _buildPlaceSearchField(),
              const SizedBox(height: 12),
              // Use current location button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _gettingLocation ? null : _fetchCurrentLocation,
                  icon: _gettingLocation
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.my_location, size: 16),
                  label: const Text('USE MY LOCATION'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: blueAccent.withValues(alpha: 0.1),
                    foregroundColor: blueAccent,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            // Map
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 200,
                child: Stack(
                  children: [
                    FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: _pinnedLocation,
                        initialZoom: 15,
                        onTap: _isAiQuest
                            ? null
                            : (tapPos, point) =>
                                  _applyPin(point, source: 'tap'),
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png',
                          userAgentPackageName: 'com.questlift.app',
                        ),
                        if (_locationPinned)
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: _pinnedLocation,
                                width: 40,
                                height: 40,
                                child: const Icon(
                                  Icons.location_on,
                                  color: dangerRed,
                                  size: 40,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    if (!_isAiQuest)
                      Positioned(
                        bottom: 6,
                        right: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            children: [
                              Icon(
                                Icons.touch_app,
                                color: Colors.white54,
                                size: 11,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Tap to pin',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Place name search field with live Nominatim results dropdown.
  Widget _buildPlaceSearchField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'SEARCH PLACE / LOCATION',
          style: TextStyle(
            color: Colors.white38,
            fontSize: 10,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),

        // Search field
        TextField(
          controller: _searchController,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          textInputAction: TextInputAction.search,
          onChanged: _onSearchChanged,
          onSubmitted: (q) {
            if (q.trim().isNotEmpty) _searchPlaces(q.trim());
          },
          decoration: InputDecoration(
            prefixIcon: const Icon(
              Icons.search,
              color: Colors.blueAccent,
              size: 20,
            ),
            suffixIcon: _isSearching
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.blueAccent,
                      ),
                    ),
                  )
                : _searchController.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(
                      Icons.clear,
                      color: Colors.white38,
                      size: 18,
                    ),
                    onPressed: () => setState(() {
                      _searchController.clear();
                      _searchResults = [];
                    }),
                  )
                : null,
            hintText: 'e.g. Eiffel Tower, IIT Bombay, CP Mall…',
            hintStyle: const TextStyle(color: Colors.white24, fontSize: 13),
            filled: true,
            fillColor: bg,
            contentPadding: const EdgeInsets.symmetric(
              vertical: 14,
              horizontal: 16,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: blueAccent.withValues(alpha: 0.6)),
            ),
          ),
        ),

        // Results list (below the field, inside a clipped container)
        if (_isSearching) ...[
          const SizedBox(height: 8),
          const Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.blueAccent,
              ),
            ),
          ),
        ] else if (_searchRan && _searchResults.isEmpty) ...[
          const SizedBox(height: 8),
          Center(
            child: Text(
              'No places found — try a different name',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
          ),
        ] else if (_searchResults.isNotEmpty) ...[
          const SizedBox(height: 4),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1C1C25),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: blueAccent.withValues(alpha: 0.25)),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _searchResults.length,
              separatorBuilder: (_, __) =>
                  const Divider(color: Colors.white10, height: 1),
              itemBuilder: (_, i) {
                final feature = _searchResults[i];
                final props =
                    feature['properties'] as Map<String, dynamic>? ?? {};
                final name = props['name']?.toString() ?? '';
                final city =
                    props['city']?.toString() ??
                    props['town']?.toString() ??
                    '';
                final state = props['state']?.toString() ?? '';
                final country = props['country']?.toString() ?? '';
                final title = name.isNotEmpty
                    ? name
                    : (city.isNotEmpty ? city : country);
                final subtitle = [
                  if (city.isNotEmpty && city != title) city,
                  if (state.isNotEmpty) state,
                  if (country.isNotEmpty) country,
                ].join(', ');

                return InkWell(
                  onTap: () => _selectPlace(feature),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: blueAccent.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.place,
                            color: Colors.blueAccent,
                            size: 14,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (subtitle.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  subtitle,
                                  style: const TextStyle(
                                    color: Colors.white38,
                                    fontSize: 11,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.arrow_forward_ios,
                          color: Colors.white24,
                          size: 12,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  // ── Temporal Loop ──────────────────────────────────────────────────────────

  Widget _buildTemporalLoop() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(LucideIcons.refreshCcw, color: accent, size: 20),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TEMPORAL LOOP',
                  style: GoogleFonts.orbitron(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                Text(
                  'Quest auto-resets daily',
                  style: TextStyle(color: Colors.white38, fontSize: 10),
                ),
              ],
            ),
          ),
          Checkbox(
            value: _temporalLoop,
            onChanged: _isAiQuest
                ? null
                : (v) => setState(() => _temporalLoop = v!),
            activeColor: accent,
          ),
        ],
      ),
    );
  }

  // ── Reward Preview ─────────────────────────────────────────────────────────

  Widget _buildRewardPreview() {
    final xp = _effectiveXp;
    final typeLabel = _selectedType == 'LEETCODE'
        ? '$_leetcodeDifficulty LeetCode'
        : _selectedType;

    return Center(
      child: Column(
        children: [
          Text(
            'REWARD PREVIEW',
            style: GoogleFonts.orbitron(
              color: Colors.white38,
              letterSpacing: 2,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '+$xp XP',
            style: GoogleFonts.orbitron(
              color: accent,
              fontSize: 40,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            typeLabel,
            style: TextStyle(
              color: accent.withValues(alpha: 0.6),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  // ── Create Button ──────────────────────────────────────────────────────────

  Widget _buildCreateButton() {
    return SizedBox(
      width: double.infinity,
      height: 60,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: blueAccent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          elevation: 6,
          shadowColor: blueAccent.withValues(alpha: 0.5),
        ),
        onPressed: _saveQuest,
        icon: Icon(
          widget.editQuestId != null
              ? Icons.auto_fix_high
              : Icons.rocket_launch,
          color: Colors.white,
        ),
        label: Text(
          widget.editQuestId != null ? 'UPLINK CHANGES' : 'CREATE QUEST',
          style: GoogleFonts.orbitron(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.5,
          ),
        ),
      ),
    );
  }

  // ── YouTube Video URL Field ────────────────────────────────────────────────

  Widget _buildVideoUrlField() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFEF4444).withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.play_circle_fill,
                  color: Color(0xFFEF4444),
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'STUDY VIDEO (OPTIONAL)',
                    style: GoogleFonts.orbitron(
                      color: const Color(0xFFEF4444),
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      letterSpacing: 1,
                    ),
                  ),
                  Text(
                    'Link a YouTube video to this quest',
                    style: TextStyle(color: Colors.white38, fontSize: 10),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _videoUrlController,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              prefixIcon: const Icon(
                Icons.link,
                color: Color(0xFFEF4444),
                size: 18,
              ),
              hintText: 'https://youtube.com/watch?v=...',
              hintStyle: const TextStyle(color: Colors.white24, fontSize: 12),
              filled: true,
              fillColor: bg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  IconData _typeIcon(String type) {
    switch (type) {
      case 'FOCUS':
        return LucideIcons.brain;
      case 'MOVEMENT':
        return LucideIcons.navigation;
      case 'STUDY':
        return LucideIcons.bookOpen;
      case 'REST':
        return LucideIcons.moon;
      case 'LEETCODE':
        return LucideIcons.code2;
      case 'SELF':
        return LucideIcons.userCheck;
      default:
        return LucideIcons.helpCircle;
    }
  }

  Color _typeColor(String type) {
    switch (type.toUpperCase()) {
      case 'FOCUS':
        return const Color(0xFFF472B6);
      case 'MOVEMENT':
        return const Color(0xFF4ADE80);
      case 'STUDY':
        return const Color(0xFF8B5CF6);
      case 'REST':
        return const Color(0xFF60A5FA);
      case 'LEETCODE':
        return const Color(0xFFF97316);
      case 'SELF':
        return const Color(0xFFFFD700); // Gold for Personal Quests
      default:
        return Colors.white38;
    }
  }
}
