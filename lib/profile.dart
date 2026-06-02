import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:percent_indicator/linear_percent_indicator.dart';
import 'package:quest_lift/settings_screen.dart';
import 'package:quest_lift/widgets/base_scaffold.dart';
import 'package:quest_lift/xp_utils.dart';

import 'services/auth_service.dart';

class ProfileScreen extends StatefulWidget {
  final bool isContent;
  const ProfileScreen({super.key, this.isContent = false});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const accent = Color(0xFF8B5CF6);
  static const neonGreen = Color(0xFF2DFF8F);
  static const cardBg = Color(0xFF1A1230);

  final AuthService _authService = AuthService();
  Map<String, dynamic>? userData;
  Set<String> activityDates = {};
  bool _isLoading = true;

  Map<String, dynamic> stats = {
    'questsCompleted': 0,
    'focusHours': '0.0',
    'travelDistance': 0,
  };

  Map<String, bool> badges = {
    'hasLeetcode': false,
    'earlyBird': false,
    'geoTraveler': false,
  };

  int _nationalRank = 0;
  int _stateRank = 0;

  @override
  void initState() {
    super.initState();
    _fetchFullIdentity();
  }

  Future<void> _fetchFullIdentity() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final doc = await _authService.getUserData();
    final activitySnap = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('activity')
        .get();

    int qCompleted = 0;
    int fMinutes = 0;
    int mXp = 0;
    bool leet = false;
    bool early = false;
    int mQuests = 0;

    // Analytics data
    int c7 = 0, f7 = 0;
    int c30 = 0, f30 = 0;
    final now = DateTime.now();
    final sevenDaysAgo = now.subtract(const Duration(days: 7));
    final thirtyDaysAgo = now.subtract(const Duration(days: 30));

    final questsSnap = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('quests')
        .get();

    for (var d in questsSnap.docs) {
      final data = d.data();
      final status = data['status'];
      final type = data['type'] as String? ?? 'GENERAL';

      if (type == 'LEETCODE') leet = true;

      final timestamp =
          (data['completedAt'] as Timestamp?)?.toDate() ??
          (data['createdAt'] as Timestamp?)?.toDate() ??
          now;

      if (status == 'completed') {
        qCompleted++;
        if (type == 'FOCUS') {
          fMinutes += (data['durationMinutes'] as num?)?.toInt() ?? 0;
        } else if (type == 'MOVEMENT') {
          mXp += (data['xpReward'] as num?)?.toInt() ?? 0;
          mQuests++;
        }

        final completedAt = data['completedAt'] as Timestamp?;
        if (completedAt != null) {
          if (completedAt.toDate().hour < 8) early = true;
        }

        if (timestamp.isAfter(sevenDaysAgo)) c7++;
        if (timestamp.isAfter(thirtyDaysAgo)) c30++;
      } else if (status == 'FAILED') {
        if (timestamp.isAfter(sevenDaysAgo)) f7++;
        if (timestamp.isAfter(thirtyDaysAgo)) f30++;
      }
    }

    final allUsersSnap = await FirebaseFirestore.instance
        .collection('users')
        .orderBy('xp', descending: true)
        .get();
    final List<Map<String, dynamic>> allUsers = allUsersSnap.docs
        .map((e) => e.data())
        // Exclude admins from rank calculation
        .where((data) => data['isAdmin'] != true)
        .toList();

    int myNationalRank = 0;
    int myStateRank = 0;
    int sRank = 0;
    final userDataMap = doc?.data() as Map<String, dynamic>?;
    final String myState = userDataMap?['state'] as String? ?? '';

    for (int i = 0; i < allUsers.length; i++) {
      if (allUsers[i]['uid'] == user.uid) myNationalRank = i + 1;

      if (allUsers[i]['state'] == myState) {
        sRank++;
        if (allUsers[i]['uid'] == user.uid) myStateRank = sRank;
      }
    }

    if (mounted) {
      setState(() {
        if (doc != null && doc.exists) {
          userData = doc.data() as Map<String, dynamic>?;
        }
        activityDates = activitySnap.docs.map((d) => d.id).toSet();

        stats = {
          'questsCompleted': qCompleted,
          'focusHours': (fMinutes / 60).toStringAsFixed(1),
          'travelDistance': mXp,
          'analytics7': {'completed': c7, 'failed': f7},
          'analytics30': {'completed': c30, 'failed': f30},
        };

        badges = {
          'hasLeetcode': leet,
          'earlyBird': early,
          'geoTraveler': mQuests >= 5,
        };

        _nationalRank = myNationalRank;
        _stateRank = myStateRank;

        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget content = SafeArea(
      child: _isLoading
          ? const Center(child: CircularProgressIndicator(color: accent))
          : Column(
              children: [
                _topBar(),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: Column(
                      children: [
                        const SizedBox(height: 20),
                        _levelHexagon(
                          level: userData?['level']?.toString() ?? "01",
                          playerClass: userData?['playerClass'] ?? "WANDERER",
                        ),
                        const SizedBox(height: 24),
                        _userInfo(
                          codename: userData?['codename'] ?? "username",
                          location:
                              "${userData?['city'] ?? 'Cyber'}-${userData?['state'] ?? 'District 7'}",
                        ),
                        const SizedBox(height: 30),
                        _buildDynamicStatsGrid(),
                        const SizedBox(height: 30),
                        _buildSkillBadges(),
                        const SizedBox(height: 30),
                        _buildQuestAnalyticsSection(),
                        const SizedBox(height: 30),
                        _nextEvolutionCard(xp: userData?['xp'] ?? 0),
                        const SizedBox(height: 100),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );

    if (widget.isContent) return content;

    return BaseScaffold(
      showAiFab: false,
      backgroundColor: const Color(0xFF0B0616),
      body: content,
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (!widget.isContent)
            _circleIconButton(
              icon: LucideIcons.chevronLeft,
              onTap: () => Navigator.pop(context),
            )
          else
            const SizedBox(width: 45),
          Text(
            "OPERATOR PROFILE",
            style: GoogleFonts.orbitron(
              color: Colors.white,
              letterSpacing: 4,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          _circleIconButton(
            icon: LucideIcons.settings,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _circleIconButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 45,
        height: 45,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white10),
          color: cardBg,
        ),
        child: Icon(icon, color: accent, size: 20),
      ),
    );
  }

  Widget _levelHexagon({required String level, required String playerClass}) {
    return Column(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            const Icon(
              LucideIcons.hexagon,
              size: 140,
              color: Color(0xFF1A1A24),
            ),
            Icon(
              LucideIcons.hexagon,
              size: 145,
              color: accent.withAlpha(76), // 0.3 * 255
            ),
            Column(
              children: [
                const Icon(Icons.school, color: accent, size: 30),
                const Text(
                  "LEVEL",
                  style: TextStyle(
                    color: Colors.white38,
                    fontSize: 10,
                    letterSpacing: 1,
                  ),
                ),
                Text(
                  level.padLeft(2, '0'),
                  style: GoogleFonts.orbitron(
                    fontSize: 42,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),
        Transform.translate(
          offset: const Offset(0, -10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withAlpha(200),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: neonGreen.withAlpha(100)),
              boxShadow: [
                BoxShadow(
                  color: neonGreen.withAlpha(50),
                  blurRadius: 10,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Text(
              playerClass.toUpperCase(),
              style: GoogleFonts.orbitron(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: neonGreen,
                letterSpacing: 2,
                shadows: [
                  const Shadow(color: neonGreen, blurRadius: 10),
                  const Shadow(color: neonGreen, blurRadius: 20),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _userInfo({required String codename, required String location}) {
    return Column(
      children: [
        Text(
          "@$codename",
          style: GoogleFonts.inter(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(LucideIcons.mapPin, color: Colors.white38, size: 14),
            const SizedBox(width: 6),
            Text(
              location,
              style: const TextStyle(color: Colors.white38, fontSize: 14),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _rankPill("National #$_nationalRank", Colors.orangeAccent),
            const SizedBox(width: 8),
            _rankPill("State #$_stateRank", Colors.blueAccent),
          ],
        ),
      ],
    );
  }

  Widget _rankPill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(100)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildDynamicStatsGrid() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "COMBAT STATISTICS",
          style: GoogleFonts.orbitron(
            color: Colors.white54,
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _glassStatCard(
                label: "QUESTS\nCOMPLETED",
                value: stats['questsCompleted'].toString(),
                icon: LucideIcons.checkCircle,
                color: neonGreen,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _glassStatCard(
                label: "MISSIONS\nFAILED",
                value: (userData?['failedMissions'] ?? 0).toString(),
                icon: LucideIcons.xCircle,
                color: const Color(0xFFFF4C6A),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _glassStatCard(
                label: "FOCUS\nHOURS",
                value: stats['focusHours'].toString(),
                icon: LucideIcons.clock,
                color: Colors.orangeAccent,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _glassStatCard(
                label: "TRAVEL\nXP",
                value: "${stats['travelDistance']}",
                icon: LucideIcons.footprints,
                color: Colors.blueAccent,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _glassStatCard({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
          decoration: BoxDecoration(
            color: Colors.white.withAlpha(10), // white10
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withAlpha(20)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 24),
              const SizedBox(height: 12),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 9,
                  letterSpacing: 1,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSkillBadges() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "ACHIEVEMENTS",
          style: GoogleFonts.orbitron(
            color: Colors.white54,
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
          ),
        ),
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              // Novice — always shown as the starting badge
              _badgeChip("Novice", true, LucideIcons.star),
              // Earned badges — only appear once unlocked
              if (badges['hasLeetcode'] == true)
                _badgeChip("Code Ninja", true, LucideIcons.terminal),
              if (badges['earlyBird'] == true)
                _badgeChip("Early Bird", true, LucideIcons.sunrise),
              if (badges['geoTraveler'] == true)
                _badgeChip("Geo-Traveler", true, LucideIcons.map),
            ],
          ),
        ),
      ],
    );
  }

  Widget _badgeChip(String text, bool active, IconData icon) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          margin: const EdgeInsets.only(right: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: active ? accent.withAlpha(50) : cardBg.withAlpha(150),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: active ? accent : Colors.white10),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: accent.withAlpha(50),
                      blurRadius: 10,
                      spreadRadius: 2,
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: active ? accent : Colors.white38),
              const SizedBox(width: 8),
              Text(
                text,
                style: TextStyle(
                  color: active ? Colors.white : Colors.white54,
                  fontWeight: active ? FontWeight.bold : FontWeight.normal,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuestAnalyticsSection() {
    final Map<String, int> stats7 = Map<String, int>.from(
      stats['analytics7'] ?? {'completed': 0, 'failed': 0},
    );
    final Map<String, int> stats30 = Map<String, int>.from(
      stats['analytics30'] ?? {'completed': 0, 'failed': 0},
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "QUEST PERFORMANCE",
          style: GoogleFonts.orbitron(
            color: Colors.white54,
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _analyticsCard(
                title: "LAST 7 DAYS",
                completed: stats7['completed']!,
                failed: stats7['failed']!,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _analyticsCard(
                title: "LAST 30 DAYS",
                completed: stats30['completed']!,
                failed: stats30['failed']!,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _analyticsCard({
    required String title,
    required int completed,
    required int failed,
  }) {
    final total = completed + failed;
    final successRate = total == 0 ? 0.0 : (completed / total);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.orbitron(
              color: accent,
              fontSize: 9,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _statMini(completed.toString(), "DONE", neonGreen),
              _statMini(failed.toString(), "LOST", const Color(0xFFFF4C6A)),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: successRate,
              backgroundColor: const Color(0xFFFF4C6A).withValues(alpha: 0.1),
              color: neonGreen,
              minHeight: 4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "${(successRate * 100).toInt()}% SUCCESS RATE",
            style: const TextStyle(
              color: Colors.white38,
              fontSize: 8,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statMini(String value, String label, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: GoogleFonts.orbitron(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 8,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _nextEvolutionCard({required int xp}) {
    final int currentLevel = XpUtils.currentLevel(xp);
    final int nextLevel = currentLevel + 1;
    final int xpInLevel = XpUtils.xpInCurrentLevel(xp);
    final int xpForLevel = XpUtils.xpNeededForCurrentLevel(xp);
    final int xpToNext = xpForLevel - xpInLevel;
    final double progress = XpUtils.levelProgress(xp);

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withAlpha(10), // Glassmorphism container
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withAlpha(20)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "NEXT EVOLUTION",
                    style: GoogleFonts.orbitron(
                      color: accent,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                      letterSpacing: 2,
                    ),
                  ),
                  Text(
                    "$xpToNext XP to go",
                    style: const TextStyle(color: Colors.white38, fontSize: 11),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                "Level $nextLevel",
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              LinearPercentIndicator(
                percent: progress.clamp(0.0, 1.0),
                lineHeight: 8,
                progressColor: accent,
                backgroundColor: Colors.white12,
                barRadius: const Radius.circular(10),
                padding: EdgeInsets.zero,
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "IN LEVEL: $xpInLevel XP",
                    style: const TextStyle(color: Colors.white38, fontSize: 10),
                  ),
                  Text(
                    "TARGET: $xpForLevel XP",
                    style: const TextStyle(color: Colors.white38, fontSize: 10),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

