import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:quest_lift/widgets/base_scaffold.dart';
import 'package:quest_lift/widgets/shimmer_skeleton.dart';
import 'package:quest_lift/xp_utils.dart';
import 'package:quest_lift/guild_members_screen.dart';


class RankingsScreen extends StatefulWidget {
  final bool isContent;
  const RankingsScreen({super.key, this.isContent = false});

  @override
  State<RankingsScreen> createState() => _RankingsScreenState();
}

class _RankingsScreenState extends State<RankingsScreen>
    with SingleTickerProviderStateMixin {
  static const bgDark = Color(0xFF0B0616);
  static const cardDark = Color(0xFF1A1230);
  static const purple = Color(0xFF8B5CF6);
  static const neonGreen = Color(0xFF2DFF8F);

  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _allPlayers = [];
  Map<String, dynamic>? _currentUserData;
  bool _isLoading = true;
  String _searchQuery = "";

  @override
  void initState() {
    super.initState();
    _fetchLeaderboardData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchLeaderboardData() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      final query = await FirebaseFirestore.instance.collection('users').get();
      var players = query.docs
          .map((doc) => doc.data())
          // Exclude admins — regular users and 'self' users compete with each other
          .where((data) {
            final role = data['role'] as String?;
            final mentorRoles = ['faculty', 'coach', 'manager', 'admin'];
            return !mentorRoles.contains(role);
          })
          .toList();

      players.sort((a, b) {
        final aXp = (a['xp'] as num?)?.toInt() ?? 0;
        final bXp = (b['xp'] as num?)?.toInt() ?? 0;
        return bXp.compareTo(aXp);
      });

      Map<String, dynamic>? myData;
      if (user != null) {
        // Find current user data from all docs (including mentors who are excluded from the 'players' leaderboard)
        for (var doc in query.docs) {
          final data = doc.data();
          if (data['uid'] == user.uid) {
            myData = data;
            break;
          }
        }
      }

      if (mounted) {
        setState(() {
          _allPlayers = players;
          _currentUserData = myData;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _getLeagueName(int level) {
    if (level < 5) return 'BRONZE LEAGUE';
    if (level < 10) return 'SILVER LEAGUE';
    if (level < 20) return 'GOLD LEAGUE';
    return 'PLATINUM LEAGUE';
  }

  Color _getLeagueColor(int level) {
    if (level < 5) return Colors.brown[400]!;
    if (level < 10) return Colors.blueGrey[300]!;
    if (level < 20) return Colors.amber;
    return Colors.cyanAccent;
  }

  void _showPlayerProfile(Map<String, dynamic> player, int rank) {
    final String myGuild =
        (_currentUserData?['guildName'] ??
                _currentUserData?['guild'] ??
                _currentUserData?['orgName'] ??
                '')
            .toString();

    showDialog(
      context: context,
      builder: (context) {
        return _CyberProfileDialog(
          player: player,
          rank: rank,
          isMe: player['uid'] == _currentUserData?['uid'],
          currentUserGuild: myGuild,
          onChallenge: () {
            Navigator.pop(context);
            _issueChallengePrompt(player);
          },
        );
      },
    );
  }

  void _issueChallengePrompt(Map<String, dynamic> rival) {
    final rivalName = rival['codename'] ?? rival['name'] ?? 'Rival';
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cardDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: purple),
        ),
        title: Row(
          children: [
            const Icon(LucideIcons.terminal, color: purple),
            const SizedBox(width: 8),
            Text(
              "TACTICAL DUEL",
              style: GoogleFonts.orbitron(color: Colors.white, fontSize: 16),
            ),
          ],
        ),
        content: Text(
          "Challenge $rivalName to a LeetCode/Tactical battle? Winning grants +150 Bonus XP.",
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text(
              "CANCEL",
              style: TextStyle(color: Colors.white38),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: neonGreen),
            onPressed: () async {
              Navigator.pop(dialogContext);

              // Instant mock win for demonstration
              final user = FirebaseAuth.instance.currentUser;
              if (user != null) {
                final uid = user.uid;
                await FirebaseFirestore.instance.runTransaction((txn) async {
                  final ref = FirebaseFirestore.instance
                      .collection('users')
                      .doc(uid);
                  final snap = await txn.get(ref);
                  final currentXp = (snap.data()?['xp'] as num?)?.toInt() ?? 0;
                  final newXp = currentXp + 150;
                  final newLevel = XpUtils.currentLevel(newXp);
                  txn.update(ref, {'xp': newXp, 'level': newLevel});
                });
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Challenge Won! +150 XP Secured.',
                        style: TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      backgroundColor: neonGreen,
                    ),
                  );
                  _fetchLeaderboardData(); // refresh
                }
              }
            },
            child: const Text(
              "INITIATE",
              style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      if (widget.isContent) return const DashboardSkeleton();
      return const BaseScaffold(
        showAiFab: false,
        backgroundColor: bgDark,
        body: DashboardSkeleton(),
      );
    }

    final myLevel = XpUtils.currentLevel(
      (_currentUserData?['xp'] as num?)?.toInt() ?? 0,
    );
    final leagueName = _getLeagueName(myLevel);
    final leagueColor = _getLeagueColor(myLevel);

    final String myGuild =
        (_currentUserData?['guildName'] ??
                _currentUserData?['guild'] ??
                _currentUserData?['orgName'] ??
                '')
            .toString();
    
    List<Map<String, dynamic>> regionList = List.from(_allPlayers);
    List<Map<String, dynamic>> guildList = _allPlayers.where((p) {
      final pGuild = (p['guildName'] ?? p['guild'] ?? p['orgName'] ?? '');
      return pGuild.toString().isNotEmpty && pGuild == myGuild;
    }).toList();

    final String myRole = (_currentUserData?['role'] ?? '').toString().toLowerCase();
    final bool isSelfType = myRole == 'self';

    final bool hasGuild = !isSelfType &&
        myGuild.isNotEmpty &&
        myGuild.toLowerCase() != 'self' &&
        myGuild.toLowerCase() != 'unassigned' &&
        myGuild.toLowerCase() != 'none';

    Widget content = DefaultTabController(
      length: 2,
      child: Column(
        children: [
          /// HEADER
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
            child: Text(
              "OPERATIVE RANKINGS",
              style: GoogleFonts.orbitron(
                color: Colors.white,
                fontSize: 18,
                letterSpacing: 2,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          /// SEARCH BAR
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            child: TextField(
              controller: _searchController,
              style: const TextStyle(color: Colors.white),
              onChanged: (val) {
                setState(() {
                  _searchQuery = val.toLowerCase();
                });
              },
              decoration: InputDecoration(
                hintText: "Search Operative or Guild...",
                hintStyle: const TextStyle(color: Colors.white38),
                prefixIcon: const Icon(LucideIcons.search, color: purple),
                filled: true,
                fillColor: cardDark,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          /// LEAGUE CARD
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardDark,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: leagueColor.withAlpha(100),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: leagueColor.withAlpha(20),
                  blurRadius: 15,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Row(
              children: [
                Icon(LucideIcons.shield, size: 30, color: leagueColor),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      leagueName,
                      style: GoogleFonts.orbitron(
                        color: leagueColor,
                        fontSize: 14,
                        letterSpacing: 1,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      "KEEP CLIMBING!",
                      style: TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ],
                ),
              ],
            ),
          ),

          /// TABS
          TabBar(
            indicatorColor: purple,
            labelColor: purple,
            labelStyle: GoogleFonts.orbitron(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.5,
            ),
            tabs: [
              const Tab(text: "GUILD"),
              const Tab(text: "REGION"),
            ],
          ),

          const SizedBox(height: 10),

          /// TAB VIEWS
          Expanded(
            child: TabBarView(
              children: [
                _buildRankList(hasGuild ? guildList : [], "GUILD"),
                _buildRankList(regionList, "REGION"),
              ],
            ),
          ),
        ],
      ),
    );

    if (widget.isContent) return SafeArea(child: content);

    return BaseScaffold(
      showAiFab: false,
      backgroundColor: bgDark,
      body: SafeArea(child: content),
    );
  }

  Widget _buildRankList(List<Map<String, dynamic>> rawList, String scope) {
    if (scope == "GUILD" && rawList.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(LucideIcons.shieldAlert, color: Colors.white24, size: 48),
            const SizedBox(height: 16),
            Text(
              "Join a Guild to view institutional rankings.",
              textAlign: TextAlign.center,
              style: GoogleFonts.orbitron(color: Colors.white38, fontSize: 10),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: rawList.length,
      itemBuilder: (context, index) {
        final player = rawList[index];
        final int rank = index + 1;
        final int xp = (player['xp'] as num?)?.toInt() ?? 0;
        final int level = XpUtils.currentLevel(xp);
        final String name = player['codename'] ?? player['name'] ?? 'Unknown';

        final bool isMe = player['uid'] == _currentUserData?['uid'];
        final bool isTop3 =
            rank <= 3 && _searchQuery.isEmpty; // only glow if actual top 3

        final int streak = (player['streak'] as num?)?.toInt() ?? 0;
        final bool upwardTrend = streak > 0 || rank == 1;

        return GestureDetector(
          onTap: () => _showPlayerProfile(player, rank),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardDark,
              borderRadius: BorderRadius.circular(16),
              border: isMe
                  ? Border.all(color: purple, width: 2)
                  : Border.all(color: Colors.white10),
              boxShadow: isTop3
                  ? [
                      BoxShadow(
                        color: rank == 1
                            ? Colors.amber.withAlpha(50)
                            : rank == 2
                            ? Colors.blueGrey.withAlpha(50)
                            : Colors.brown.withAlpha(50),
                        blurRadius: 15,
                        spreadRadius: 2,
                      ),
                    ]
                  : null,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: Text(
                    "#$rank",
                    style: TextStyle(
                      color: rank == 1
                          ? Colors.amber
                          : rank == 2
                          ? Colors.grey[300]
                          : rank == 3
                          ? Colors.brown[300]
                          : Colors.white54,
                      fontSize: rank <= 3 ? 16 : 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Icon(
                  upwardTrend
                      ? LucideIcons.trendingUp
                      : LucideIcons.trendingDown,
                  color: upwardTrend ? neonGreen : Colors.redAccent,
                  size: 14,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: TextStyle(
                          color: isMe ? purple : Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        "Lv.$level",
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  "$xp XP",
                  style: const TextStyle(
                    color: Colors.orange,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}


class _CyberProfileDialog extends StatefulWidget {
  final Map<String, dynamic> player;
  final int rank;
  final bool isMe;
  final String currentUserGuild;
  final VoidCallback onChallenge;

  const _CyberProfileDialog({
    required this.player,
    required this.rank,
    required this.isMe,
    required this.currentUserGuild,
    required this.onChallenge,
  });

  @override
  State<_CyberProfileDialog> createState() => _CyberProfileDialogState();
}

class _CyberProfileDialogState extends State<_CyberProfileDialog> {
  bool _isLoading = true;
  int _missionsCleared = 0;
  double _focusPowerHrs = 0.0;
  int _worldTraveledXp = 0;
  final Map<String, bool> _badges = {
    'hasLeetcode': false,
    'earlyBird': false,
    'geoTraveler': false,
    'regionalHero': false,
  };

  @override
  void initState() {
    super.initState();
    _fetchStats();
  }

  Future<void> _fetchStats() async {
    try {
      final uid = widget.player['uid'];
      if (uid == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }
      final questsSnap = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('quests')
          .where('status', isEqualTo: 'completed')
          .get();

      int mCleared = 0;
      int fMins = 0;
      int wXp = 0;
      bool hasLeet = false;
      bool eBird = false;
      int geoCount = 0;

      for (var d in questsSnap.docs) {
        mCleared++;
        final data = d.data();
        final type = data['type'] as String? ?? 'GENERAL';

        if (type == 'LEETCODE') hasLeet = true;
        if (type == 'FOCUS') {
          fMins += (data['durationMinutes'] as num?)?.toInt() ?? 0;
        } else if (type == 'MOVEMENT') {
          wXp += (data['xpReward'] as num?)?.toInt() ?? 0;
          geoCount++;
        }

        final completedAt = data['completedAt'] as Timestamp?;
        if (completedAt != null && completedAt.toDate().hour < 8) {
          eBird = true;
        }
      }

      if (mounted) {
        setState(() {
          _missionsCleared = mCleared;
          _focusPowerHrs = fMins / 60.0;
          _worldTraveledXp = wXp;
          _badges['hasLeetcode'] = hasLeet;
          _badges['earlyBird'] = eBird;
          _badges['geoTraveler'] = geoCount >= 5;
          _badges['regionalHero'] = widget.rank <= 10;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: ShimmerSkeleton(width: double.infinity, height: 150, borderRadius: 20),
      );
    }

    final name =
        widget.player['codename'] ?? widget.player['name'] ?? 'Unknown';
    final xp = (widget.player['xp'] as num?)?.toInt() ?? 0;
    final level = XpUtils.currentLevel(xp);
    final xpInLvl = XpUtils.xpInCurrentLevel(xp);
    final xpNeed = XpUtils.xpNeededForCurrentLevel(xp);
    final prog = XpUtils.levelProgress(xp);
    const neonCyan = Color(0xFF00E5FF);
    final playerClass =
        widget.player['playerClass']?.toString().toUpperCase() ?? 'WANDERER';
    final guild = (widget.player['guildName'] ?? widget.player['guild'] ?? widget.player['orgName'] ?? 'NONE').toString().toUpperCase();
    final streak = (widget.player['streak'] as num?)?.toInt() ?? 0;

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: MediaQuery.of(context).size.width * 0.9,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: neonCyan.withValues(alpha: 0.8), width: 2),
            boxShadow: [
              BoxShadow(
                color: neonCyan.withValues(alpha: 0.4),
                blurRadius: 20,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Avatar Glow
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.amberAccent, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.amberAccent.withValues(alpha: 0.4),
                      blurRadius: 15,
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(
                    LucideIcons.hexagon,
                    color: Colors.amberAccent,
                    size: 40,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Name & Trend
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    name.toUpperCase(),
                    style: GoogleFonts.orbitron(
                      fontSize: 20,
                      color: neonCyan,
                      fontWeight: FontWeight.bold,
                      shadows: [
                        Shadow(
                          color: neonCyan.withValues(alpha: 0.8),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                  ),
                  if (streak > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.tealAccent),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.arrow_upward,
                            color: Colors.tealAccent,
                            size: 12,
                          ),
                          Text(
                            "+$streak RANK",
                            style: const TextStyle(
                              color: Colors.tealAccent,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),

              // Title and Guild
              Text(
                "TITLE: $playerClass",
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                "GUILD: $guild",
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  letterSpacing: 1,
                ),
              ),

              const SizedBox(height: 24),

              // Progress Bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "$xpInLvl / $xpNeed XP",
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  Text(
                    "LEVEL $level",
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 12,
                      decoration: BoxDecoration(
                        color: Colors.white10,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: prog,
                        child: Container(
                          decoration: BoxDecoration(
                            color: neonCyan,
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: [
                              BoxShadow(
                                color: neonCyan.withValues(alpha: 0.6),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    "$level",
                    style: GoogleFonts.orbitron(
                      fontSize: 24,
                      color: neonCyan,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // 3 Stats Grid
              Row(
                children: [
                  Expanded(
                    child: _statBox("MISSIONS\nCLEARED", "$_missionsCleared"),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _statBox(
                      "FOCUS\nPOWER (HRS)",
                      _focusPowerHrs.toStringAsFixed(1),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _statBox(
                      "WORLD\nTRAVELED (XP)",
                      "$_worldTraveledXp",
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // Achievements
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  "ACHIEVEMENTS",
                  style: GoogleFonts.orbitron(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _badgeIcon(
                    "CODE NINJA",
                    LucideIcons.terminal,
                    _badges['hasLeetcode'] ?? false,
                    Colors.cyan,
                  ),
                  _badgeIcon(
                    "GEO-TRAVELER",
                    LucideIcons.map,
                    _badges['geoTraveler'] ?? false,
                    Colors.purpleAccent,
                  ),
                  _badgeIcon(
                    "EARLY BIRD",
                    LucideIcons.sunrise,
                    _badges['earlyBird'] ?? false,
                    Colors.orangeAccent,
                  ),
                  _badgeIcon(
                    "REGIONAL HERO",
                    LucideIcons.crown,
                    _badges['regionalHero'] ?? false,
                    neonCyan,
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // Buttons
              Row(
                children: [
                  if (!widget.isMe)
                    Expanded(
                      child: Container(
                        height: 44,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: neonCyan),
                          boxShadow: [
                            BoxShadow(
                              color: neonCyan.withValues(alpha: 0.2),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: widget.onChallenge,
                          child: Center(
                            child: Text(
                              "CHALLENGE",
                              style: GoogleFonts.orbitron(
                                color: neonCyan,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (!widget.isMe) const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white38),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          Navigator.pop(context);
                          final targetGuild = (widget.player['guildName'] ?? 
                                              widget.player['guild'] ?? 
                                              widget.player['orgName'] ?? 
                                              '').toString();
                          
                          if (targetGuild.isNotEmpty && targetGuild.toLowerCase() != 'none') {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => GuildMembersScreen(orgName: targetGuild),
                              ),
                            );
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Operative has no Guild assigned.")),
                            );
                          }
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              LucideIcons.search,
                              color: Colors.white,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              "VIEW GUILD",
                              style: GoogleFonts.orbitron(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statBox(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 9,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: GoogleFonts.orbitron(
              color: const Color(0xFF00E5FF),
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _badgeIcon(String label, IconData icon, bool active, Color color) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: active ? color : Colors.white24,
              width: 2,
            ),
            boxShadow: active
                ? [BoxShadow(color: color.withValues(alpha: 0.4), blurRadius: 10)]
                : null,
          ),
          child: Icon(icon, color: active ? color : Colors.white24, size: 24),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : Colors.white38,
            fontSize: 8,
          ),
        ),
      ],
    );
  }
}
