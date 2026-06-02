import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons/lucide_icons.dart';

import 'widgets/shimmer_skeleton.dart';
import 'activity_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  DESIGN TOKENS
// ─────────────────────────────────────────────────────────────────────────────

const _bg = Color(0xFF0B0616);
const _card = Color(0xFF1A1230);
const _accent = Color(0xFF8B5CF6);
const _danger = Color(0xFFFF4C6A);
const _green = Color(0xFF059669);
const _amber = Color(0xFFD97706);
const _surface = Color(0xFF130D22);

// Mentor roles (consistent with AdminDashboard)
const _mentorRoles = {'faculty', 'coach', 'manager', 'admin'};

// ─────────────────────────────────────────────────────────────────────────────
//  SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class GuildMembersScreen extends StatefulWidget {
  final String orgName;
  final String? assignToBatch;
  const GuildMembersScreen({
    super.key,
    required this.orgName,
    this.assignToBatch,
  });

  @override
  State<GuildMembersScreen> createState() => _GuildMembersScreenState();
}

class _GuildMembersScreenState extends State<GuildMembersScreen> {
  final _db = FirebaseFirestore.instance;

  // ── Search state ──────────────────────────────────────────────────────────
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  final Set<String> _selectedMemberIds = {};
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(
      () => setState(() => _searchQuery = _searchCtrl.text.trim().toLowerCase()),
    );
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ─── Helpers ───────────────────────────────────────────────────────────────

  bool _isLearner(Map<String, dynamic> d) {
    final role = (d['role'] as String? ?? '').toLowerCase();
    return !_mentorRoles.contains(role);
  }

  List<QueryDocumentSnapshot> _applyFilters(List<QueryDocumentSnapshot> docs) {
    return docs.where((doc) {
      final d = doc.data() as Map<String, dynamic>;
      final name = (d['codename'] as String? ?? d['name'] as String? ?? '').toLowerCase();
      final batchName = (d['batchName'] as String? ?? '');

      final matchSearch = _searchQuery.isEmpty || name.contains(_searchQuery);
      
      // If we are assigning TO a batch, show everyone NOT in that batch.
      // Else just show everyone or everyone in the specific batch if needed.
      bool matchBatch = true;
      if (widget.assignToBatch != null) {
        matchBatch = batchName != widget.assignToBatch;
      }

      return matchSearch && matchBatch;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildSearchBar(),
            Expanded(child: _buildMemberList()),
          ],
        ),
      ),
      floatingActionButton: (widget.assignToBatch != null && _selectedMemberIds.isNotEmpty)
          ? FloatingActionButton.extended(
              onPressed: _isProcessing ? null : _assignSelectedToBatch,
              backgroundColor: _accent,
              icon: _isProcessing 
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.group_add_rounded),
              label: Text(
                'ASSIGN ${_selectedMemberIds.length} TO ${widget.assignToBatch?.toUpperCase()}',
                style: GoogleFonts.orbitron(fontSize: 10, fontWeight: FontWeight.bold),
              ),
            )
          : null,
    );
  }

  Future<void> _assignSelectedToBatch() async {
    if (widget.assignToBatch == null) return;
    setState(() => _isProcessing = true);
    
    try {
      final batch = _db.batch();
      for (final uid in _selectedMemberIds) {
        batch.update(_db.collection('users').doc(uid), {
          'batchName': widget.assignToBatch,
        });
      }
      await batch.commit();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Succesfully assigned members to ${widget.assignToBatch}'),
            backgroundColor: _green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: _danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 12, 16, 8),
      decoration: const BoxDecoration(
        color: _surface,
        border: Border(bottom: BorderSide(color: Colors.white10)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white60,
              size: 20,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GUILD ROSTER',
                  style: GoogleFonts.orbitron(
                    color: _accent,
                    fontSize: 11,
                    letterSpacing: 2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.orgName.toUpperCase(),
                  style: const TextStyle(color: Colors.white38, fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const Icon(LucideIcons.shield, color: _accent, size: 20),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      color: _surface,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: TextField(
        controller: _searchCtrl,
        style: const TextStyle(color: Colors.white, fontSize: 13),
        decoration: InputDecoration(
          hintText: 'Search Operative...',
          hintStyle: const TextStyle(color: Colors.white24, fontSize: 13),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: _accent.withValues(alpha: .5),
            size: 18,
          ),
          filled: true,
          fillColor: _card,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.white12),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.white12),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _accent, width: 1.5),
          ),
        ),
      ),
    );
  }

  Widget _buildMemberList() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('users')
          .where('guildName', isEqualTo: widget.orgName)
          .snapshots(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return ListView.builder(
            itemCount: 5,
            padding: const EdgeInsets.all(20),
            itemBuilder: (context, index) => const SecurityProtocolSkeleton(),
          );
        }
        
        final raw = snap.data?.docs ?? [];
        final learners = raw
            .where((d) => _isLearner(d.data() as Map<String, dynamic>))
            .toList()
          ..sort((a, b) {
            final xpA = ((a.data() as Map)['xp'] as num? ?? 0).toInt();
            final xpB = ((b.data() as Map)['xp'] as num? ?? 0).toInt();
            return xpB.compareTo(xpA);
          });
        
        final filtered = _applyFilters(learners);

        if (filtered.isEmpty) {
          return _EmptyState(
            searchActive: _searchQuery.isNotEmpty,
            orgName: widget.orgName,
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          itemCount: filtered.length,
          itemBuilder: (_, i) {
            final doc = filtered[i];
            final data = doc.data() as Map<String, dynamic>;
            return _SimpleMemberCard(
              uid: doc.id,
              data: data,
              rank: i + 1,
              isSelectionMode: widget.assignToBatch != null,
              isSelected: _selectedMemberIds.contains(doc.id),
              onSelected: (val) {
                setState(() {
                  if (val == true) {
                    _selectedMemberIds.add(doc.id);
                  } else {
                    _selectedMemberIds.remove(doc.id);
                  }
                });
              },
            );
          },
        );
      },
    );
  }
}

class _SimpleMemberCard extends StatelessWidget {
  final String uid;
  final Map<String, dynamic> data;
  final int rank;
  final bool isSelectionMode;
  final bool isSelected;
  final ValueChanged<bool?>? onSelected;

  const _SimpleMemberCard({
    required this.uid,
    required this.data,
    required this.rank,
    this.isSelectionMode = false,
    this.isSelected = false,
    this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final codename = data['codename'] ?? data['name'] ?? 'UNKNOWN';
    final level = (data['level'] as num? ?? 1).toInt();
    final xp = (data['xp'] as num? ?? 0).toInt();
    final status = (data['status'] as String? ?? 'ACTIVE').toUpperCase();
    final isAtGuild = data['isAtGuild'] as bool? ?? false;

    return GestureDetector(
      onTap: isSelectionMode 
        ? () => onSelected?.call(!isSelected)
        : () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => _MemberDetailsScreen(
                uid: uid,
                codename: codename,
                level: level,
                xp: xp,
              ),
            ),
          ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white10),
        ),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: _accent.withValues(alpha: 0.1),
              child: Text(
                "#$rank",
                style: GoogleFonts.orbitron(
                  color: _accent,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        codename,
                        style: GoogleFonts.orbitron(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (isAtGuild)
                        const Icon(Icons.location_on, color: _green, size: 12),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      _MetaPill('LVL $level', Colors.white38),
                      const SizedBox(width: 8),
                      _MetaPill(status, status == 'ACTIVE' ? _green : _danger),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  "$xp XP",
                  style: GoogleFonts.orbitron(
                    color: Colors.orangeAccent,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Text(
                  "TOTAL ENERGY",
                  style: TextStyle(color: Colors.white24, fontSize: 8),
                ),
              ],
            ),
            if (isSelectionMode) ...[
              const SizedBox(width: 8),
              Checkbox(
                value: isSelected,
                onChanged: onSelected,
                activeColor: _accent,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                side: const BorderSide(color: Colors.white24),
              ),
            ],
          ],
        ),
      ),
    );
  }
}



// ─────────────────────────────────────────────────────────────────────────────
//  BATCH DROPDOWN  — fetches available batches from organizations collection
// ─────────────────────────────────────────────────────────────────────────────

class _BatchDropdown extends StatefulWidget {
  final String orgName;
  final String? value;
  final ValueChanged<String?> onChanged;

  const _BatchDropdown({
    required this.orgName,
    required this.value,
    required this.onChanged,
  });

  @override
  State<_BatchDropdown> createState() => _BatchDropdownState();
}

class _BatchDropdownState extends State<_BatchDropdown> {
  List<String> _batches = [];

  @override
  void initState() {
    super.initState();
    _loadBatches();
  }

  Future<void> _loadBatches() async {
    final snap = await FirebaseFirestore.instance
        .collection('organizations')
        .doc(widget.orgName)
        .collection('batches')
        .get();
    final batches =
        snap.docs
            .map((d) => (d.data()['name'] as String?) ?? d.id)
            .where((b) => b.isNotEmpty)
            .toList()
          ..sort();
    if (mounted) setState(() => _batches = batches);
  }

  @override
  Widget build(BuildContext context) {
    if (_batches.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: widget.value != null
              ? _accent.withValues(alpha: .5)
              : Colors.white12,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: widget.value,
          hint: Text(
            'Batch',
            style: TextStyle(color: Colors.white38, fontSize: 12),
          ),
          dropdownColor: _card,
          iconEnabledColor: widget.value != null ? _accent : Colors.white38,
          style: TextStyle(
            color: widget.value != null ? _accent : Colors.white70,
            fontSize: 12,
            fontWeight: widget.value != null
                ? FontWeight.bold
                : FontWeight.normal,
          ),
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text(
                'All Batches',
                style: const TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ),
            ..._batches.map(
              (b) => DropdownMenuItem<String?>(value: b, child: Text(b)),
            ),
          ],
          onChanged: widget.onChanged,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  STUDENT CARD
// ─────────────────────────────────────────────────────────────────────────────

class _StudentCard extends StatefulWidget {
  final String uid;
  final Map<String, dynamic> data;
  final int rank;
  final bool isSelectMode;
  final bool isSelected;
  final bool isSelf;
  final VoidCallback onSelectToggle;
  final VoidCallback onLongPress;
  final VoidCallback onLockTap;
  final VoidCallback? onTap;

  const _StudentCard({
    required this.uid,
    required this.data,
    required this.rank,
    required this.isSelectMode,
    required this.isSelected,
    required this.isSelf,
    required this.onSelectToggle,
    required this.onLongPress,
    required this.onLockTap,
    this.onTap,
  });

  @override
  State<_StudentCard> createState() => _StudentCardState();
}

class _StudentCardState extends State<_StudentCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _pressCtrl;

  @override
  void initState() {
    super.initState();
    _pressCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
    );
  }

  @override
  void dispose() {
    _pressCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final codename = d['codename'] as String? ?? 'UNKNOWN';
    final level = (d['level'] as num? ?? 1).toInt();
    final xp = (d['xp'] as num? ?? 0).toInt();
    final batchName = d['batchName'] as String?;
    final role = d['role'] as String? ?? 'student';
    final locked = d['isRemoteLocked'] as bool? ?? false;
    final isAtGuild = d['isAtGuild'] as bool? ?? false;

    // XP progress inside current level
    final xpNeeded = level * 200;
    final xpInLevel = xp % xpNeeded;
    final progress = (xpInLevel / xpNeeded).clamp(0.0, 1.0);

    // Selection / border color
    final borderColor = widget.isSelected
        ? _accent
        : locked
        ? _danger.withValues(alpha: .5)
        : Colors.white10;

    return GestureDetector(
      onTap: widget.isSelectMode ? widget.onSelectToggle : widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: widget.isSelected
              ? _accent.withValues(alpha: .08)
              : locked
              ? _danger.withValues(alpha: .04)
              : _card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderColor),
          boxShadow: locked && !widget.isSelected
              ? [
                  BoxShadow(
                    color: _danger.withValues(alpha: .08),
                    blurRadius: 10,
                  ),
                ]
              : widget.isSelected
              ? [
                  BoxShadow(
                    color: _accent.withValues(alpha: .12),
                    blurRadius: 10,
                  ),
                ]
              : [],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Select checkbox or Rank ring ─────────────────────────────
            if (widget.isSelectMode)
              Padding(
                padding: const EdgeInsets.only(right: 12, top: 2),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: widget.isSelected ? _accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: widget.isSelected ? _accent : Colors.white24,
                      width: 1.5,
                    ),
                  ),
                  child: widget.isSelected
                      ? const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 14,
                        )
                      : null,
                ),
              )
            else
              _XpRing(progress: progress, rank: widget.rank, size: 48),

            const SizedBox(width: 14),

            // ── Info column ───────────────────────────────────────────────
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Codename + lock badge
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                codename,
                                style: GoogleFonts.orbitron(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.location_on_rounded,
                              color: isAtGuild ? _green : Colors.grey,
                              size: 14,
                            ),
                          ],
                        ),
                      ),
                      if (locked)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _danger.withValues(alpha: .15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: _danger.withValues(alpha: .4),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              Icon(Icons.lock_rounded, color: _danger, size: 9),
                              SizedBox(width: 3),
                              Text(
                                'LOCKED',
                                style: TextStyle(
                                  color: _danger,
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),

                  // Role + batchName + status + level meta
                  Wrap(
                    spacing: 6,
                    children: [
                      _MetaPill(role.toUpperCase(), _green),
                      if (batchName != null && batchName.isNotEmpty)
                        _MetaPill(batchName, _amber),
                      if (d['status'] != null && d['status'].isNotEmpty)
                        _MetaPill(d['status'].toUpperCase(), _accent),
                      _MetaPill('LVL $level', Colors.white38),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // XP label
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '$xpInLevel / $xpNeeded XP',
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 10,
                        ),
                      ),
                      Text(
                        '${(progress * 100).toStringAsFixed(0)}%',
                        style: TextStyle(
                          color: _accent.withValues(alpha: .7),
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),

                  // XP progress bar
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      backgroundColor: Colors.white10,
                      valueColor: AlwaysStoppedAnimation(
                        locked ? _danger : _accent,
                      ),
                      minHeight: 5,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 10),

            // ── Shield / Lock button ──────────────────────────────────────
            if (!widget.isSelectMode)
              GestureDetector(
                onTap: widget.onLockTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: locked
                        ? _danger.withValues(alpha: .15)
                        : _accent.withValues(alpha: .06),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: locked
                          ? _danger.withValues(alpha: .5)
                          : _accent.withValues(alpha: .2),
                    ),
                    boxShadow: locked
                        ? [
                            BoxShadow(
                              color: _danger.withValues(alpha: .2),
                              blurRadius: 8,
                            ),
                          ]
                        : [],
                  ),
                  child: Icon(
                    locked ? Icons.shield_rounded : Icons.shield_outlined,
                    color: locked ? _danger : _accent.withValues(alpha: .5),
                    size: 22,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  XP RING  — compact progress circle + rank number
// ─────────────────────────────────────────────────────────────────────────────

class _XpRing extends StatelessWidget {
  final double progress;
  final int rank;
  final double size;

  const _XpRing({
    required this.progress,
    required this.rank,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(size: Size(size, size), painter: _RingPainter(progress)),
          Text(
            '#$rank',
            style: GoogleFonts.orbitron(
              color: _accent,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  const _RingPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = (size.width - 6) / 2;
    const stroke = 3.5;

    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()
        ..color = Colors.white10
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, cy), radius: r),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        Paint()
          ..color = _accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}

// ─────────────────────────────────────────────────────────────────────────────
//  META PILL — small label chip
// ─────────────────────────────────────────────────────────────────────────────

class _MetaPill extends StatelessWidget {
  final String label;
  final Color color;
  const _MetaPill(this.label, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 8,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  EMPTY STATE
// ─────────────────────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final bool searchActive;
  final String orgName;
  const _EmptyState({required this.searchActive, required this.orgName});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              searchActive
                  ? Icons.search_off_rounded
                  : Icons.people_outline_rounded,
              color: Colors.white12,
              size: 72,
            ),
            const SizedBox(height: 20),
            Text(
              searchActive ? 'No results found' : 'No learners yet',
              style: GoogleFonts.orbitron(
                color: Colors.white38,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              searchActive
                  ? 'Try a different name or clear the filter'
                  : 'No students or trainees are registered under $orgName',
              style: const TextStyle(
                color: Colors.white24,
                fontSize: 12,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _MemberDetailsScreen extends StatelessWidget {
  final String uid;
  final String codename;
  final int level;
  final int xp;

  const _MemberDetailsScreen({
    required this.uid,
    required this.codename,
    required this.level,
    required this.xp,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        centerTitle: true,
        title: Text(
          codename,
          style: GoogleFonts.orbitron(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.5,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            // ── Stats ────────────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _statItem('LEVEL', '$level', _accent),
                  Container(width: 1, height: 40, color: Colors.white12),
                  _statItem('TOTAL XP', '$xp', _amber),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // ── Reports ──────────────────────────────────────────────────────
            _SectionHeader(title: 'NEXUS AUDIT (CALENDAR)'),
            const SizedBox(height: 16),
            ActivityScreen(
              userId: uid,
              isAdmin: true,
              isEmbedded: true,
            ),
            const SizedBox(height: 32),

            // ── Historical Stats ──────────────────────────────────────────────
            _SectionHeader(title: 'PERFORMANCE SUMMARY'),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: _ReportCard(uid: uid, days: 7)),
                const SizedBox(width: 16),
                Expanded(child: _ReportCard(uid: uid, days: 30)),
              ],
            ),
            const SizedBox(height: 32),

            // ── Mission Logs ─────────────────────────────────────────────────
            _SectionHeader(title: 'RECENT MISSION LOGS'),
            const SizedBox(height: 16),
            _MissionLogsList(uid: uid),
          ],
        ),
      ),
    );
  }

  Widget _statItem(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            color: color.withValues(alpha: .6),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: GoogleFonts.orbitron(
            color: color,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: _accent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: GoogleFonts.orbitron(
            color: Colors.white38,
            fontSize: 12,
            letterSpacing: 2,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}

class _ReportCard extends StatelessWidget {
  final String uid;
  final int days;

  const _ReportCard({required this.uid, required this.days});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, int>>(
      future: _fetchStats(uid, days),
      builder: (context, snap) {
        final data = snap.data ?? {'success': 0, 'failed': 0};
        final success = data['success']!;
        final failed = data['failed']!;
        final total = success + failed;
        final rate = total == 0 ? 0 : (success / total * 100).toInt();

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PAST $days DAYS',
                style: const TextStyle(
                  color: Colors.white38,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$rate%',
                      style: GoogleFonts.orbitron(
                        color: rate > 50 ? _green : _danger,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'SUCCESS',
                      style: TextStyle(color: Colors.white38, fontSize: 9),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: total == 0 ? 0 : success / total,
                backgroundColor: _danger.withValues(alpha: .2),
                color: _green,
                minHeight: 4,
                borderRadius: BorderRadius.circular(2),
              ),
              const SizedBox(height: 8),
              Text(
                '$success completed / $failed failed',
                style: const TextStyle(color: Colors.white24, fontSize: 10),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<Map<String, int>> _fetchStats(String uid, int days) async {
    final curAdminId = FirebaseAuth.instance.currentUser?.uid;
    final cutoff = DateTime.now().subtract(Duration(days: days));
    final snap = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('quests')
        .where('isSystemGenerated', isEqualTo: true)
        .where('createdBy', isEqualTo: curAdminId) // Privacy Filter
        .where('createdAt', isGreaterThan: Timestamp.fromDate(cutoff))
        .get();

    int s = 0;
    int f = 0;
    for (var doc in snap.docs) {
      final status = doc['status'];
      if (status == 'completed') s++;
      if (status == 'FAILED') f++;
    }
    return {'success': s, 'failed': f};
  }
}

class _MissionLogsList extends StatelessWidget {
  final String uid;
  const _MissionLogsList({required this.uid});

  @override
  Widget build(BuildContext context) {
    final curAdminId = FirebaseAuth.instance.currentUser?.uid;
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('quests')
          .where('isSystemGenerated', isEqualTo: true)
          .where('createdBy', isEqualTo: curAdminId) // Privacy Filter
          .orderBy('createdAt', descending: true)
          .limit(20)
          .snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          return const Text(
            'Error loading logs',
            style: TextStyle(color: _danger),
          );
        }
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: _accent));
        }

        final docs = snap.data?.docs ?? [];
        if (docs.isEmpty) {
          return const Center(
            child: Text(
              'No mission history found',
              style: TextStyle(color: Colors.white24),
            ),
          );
        }

        return ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (ctx, i) {
            final d = docs[i].data() as Map<String, dynamic>;
            final title = d['title'] ?? 'Unknown Mission';
            final status = d['status'] ?? 'pending';
            final date = (d['createdAt'] as Timestamp).toDate();

            Color statusColor;
            IconData statusIcon;

            if (status == 'completed') {
              statusColor = _green;
              statusIcon = Icons.check_circle_rounded;
            } else if (status == 'FAILED') {
              statusColor = _danger;
              statusIcon = Icons.cancel_rounded;
            } else {
              statusColor = _amber;
              statusIcon = Icons.hourglass_top_rounded;
            }

            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white10),
              ),
              child: Row(
                children: [
                  Icon(statusIcon, color: statusColor, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${date.day}/${date.month} • ${date.hour}:${date.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(
                            color: Colors.white38,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      status.toString().toUpperCase(),
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
