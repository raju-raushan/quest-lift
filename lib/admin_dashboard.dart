import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:quest_lift/admin_geo_picker.dart';
import 'package:quest_lift/guild_members_screen.dart';
import 'package:quest_lift/login.dart';
import 'package:quest_lift/manage_deployed_quests_screen.dart';
import 'package:quest_lift/settings_screen.dart';
import 'package:quest_lift/widgets/distraction_apps_sheet.dart';
import 'package:quest_lift/widgets/shimmer_skeleton.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  DESIGN TOKENS
// ─────────────────────────────────────────────────────────────────────────────

const _bg = Color(0xFF0B0616);
const _card = Color(0xFF1A1230);
const _accent = Color(0xFF8B5CF6);
const _green = Color(0xFF059669);
const _amber = Color(0xFFD97706);
const _danger = Color(0xFFFF4C6A);

// ─────────────────────────────────────────────────────────────────────────────

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  Map<String, dynamic>? _adminData;
  bool _loadingProfile = true;

  @override
  void initState() {
    super.initState();
    _loadAdminProfile();
  }

  Future<void> _loadAdminProfile() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    final doc = await _db.collection('users').doc(uid).get();
    if (mounted) {
      setState(() {
        _adminData = doc.data();
        _loadingProfile = false;
      });
    }
  }

  String get _orgName =>
      _adminData?['guildName'] ?? _adminData?['orgName'] ?? '';
  String get _codename => _adminData?['codename'] ?? 'Admin';

  // ─── Sign out ─────────────────────────────────────────────────────────────

  Future<void> _signOut() async {
    await _auth.signOut();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  // ─── Deploy Global Quest Modal ───────────────────────────────────────────

  Future<void> _showDeployModal() async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final xpCtrl = TextEditingController(text: '100');
    final latCtrl = TextEditingController();
    final lngCtrl = TextEditingController();
    final radiusCtrl = TextEditingController(text: '50');
    int focusMinutes = 25; // Default focus time
    String questType = 'Study';
    bool deploying = false;
    DateTime? deadline;

    // Targeting state
    String targetType = 'All'; // 'All', 'Batch', 'Members'
    String? selectedBatch;
    final Set<String> selectedMemberIds = {};
    String memberSearchQuery = '';
    final memberSearchCtrl = TextEditingController();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final isMovement = questType == 'Movement';
          final isFocus = questType == 'Focus';

          Future<void> deploy() async {
            if (titleCtrl.text.trim().isEmpty) return;
            if (deadline == null) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                SnackBar(
                  content: const Text(
                    '⚠️ Please select a deadline for the quest',
                    style: TextStyle(color: _amber),
                  ),
                  backgroundColor: _card,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  margin: const EdgeInsets.all(16),
                ),
              );
              return;
            }

            if (isMovement) {
              final lat = double.tryParse(latCtrl.text.trim());
              final lng = double.tryParse(lngCtrl.text.trim());
              if (lat == null || lng == null) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(
                    content: const Text(
                      '⚠️ Enter valid Latitude & Longitude for Movement quest',
                      style: TextStyle(color: _amber),
                    ),
                    backgroundColor: _card,
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    margin: const EdgeInsets.all(16),
                  ),
                );
                return;
              }
            }

            setModal(() => deploying = true);

            Query<Map<String, dynamic>> query = _db
                .collection('users')
                .where('guildName', isEqualTo: _orgName);

            if (targetType == 'Batch' && selectedBatch != null) {
              query = query.where('batchName', isEqualTo: selectedBatch);
            } else if (targetType == 'Members' &&
                selectedMemberIds.isNotEmpty) {
              // Note: whereIn is limited to 30 items. For larger selections, we'd need to chunk.
              // For simplicity in this minor project, we'll assume < 30 for specific selection.
              query = query.where(
                FieldPath.documentId,
                whereIn: selectedMemberIds.toList(),
              );
            }

            final members = await query.get();

            if (members.docs.isEmpty) {
              setModal(() => deploying = false);
              _snack('No target members found for deployment.');
              return;
            }

            final batch = _db.batch();
            final now = Timestamp.now();

            for (var doc in members.docs) {
              final questRef = _db
                  .collection('users')
                  .doc(doc.id)
                  .collection('quests')
                  .doc();

              final questData = <String, dynamic>{
                'title': titleCtrl.text.trim(),
                'objective': descCtrl.text.trim(),
                'xp': int.tryParse(xpCtrl.text) ?? 100,
                'type': questType.toUpperCase(),
                'status': 'active',
                'isSystemGenerated': true,
                'createdAt': now,
                'isGlobal': true,
                'guildName': _orgName,
                'orgName': _orgName,
                'assignedBy': _auth.currentUser?.uid,
                'assignedByName': _codename,
                'createdBy': _auth
                    .currentUser
                    ?.uid, // keep createdBy for backward compatibility with older quests if any
                'deadline': Timestamp.fromDate(deadline!),
              };

              if (isMovement) {
                questData['geoLat'] = double.tryParse(latCtrl.text.trim());
                questData['geoLng'] = double.tryParse(lngCtrl.text.trim());
                questData['geoRadius'] =
                    double.tryParse(radiusCtrl.text.trim()) ?? 50.0;
              }

              if (isFocus) questData['durationMinutes'] = focusMinutes;

              batch.set(questRef, questData);
            }

            await batch.commit();
            if (ctx.mounted) Navigator.pop(ctx);
            _snack('Mission Deployed to ${members.docs.length} targets!');
          }

          return SingleChildScrollView(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              left: 24,
              right: 24,
              top: 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'DEPLOY GLOBAL QUEST',
                  style: GoogleFonts.orbitron(
                    color: _accent,
                    fontSize: 14,
                    letterSpacing: 2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 24),
                _modalField(titleCtrl, 'Quest Title', Icons.title_rounded),
                const SizedBox(height: 16),
                _modalField(
                  descCtrl,
                  'Objective / Description',
                  Icons.description_rounded,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _modalField(
                        xpCtrl,
                        'XP Reward',
                        Icons.bolt_rounded,
                        keyboard: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: _bg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isMovement || isFocus
                                ? _green.withValues(alpha: .4)
                                : Colors.white12,
                          ),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: questType,
                            dropdownColor: _card,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                            ),
                            items: ['Study', 'Focus', 'Movement', 'Rest']
                                .map(
                                  (e) => DropdownMenuItem(
                                    value: e,
                                    child: Text(e),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) => setModal(() => questType = v!),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                GestureDetector(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: deadline ?? DateTime.now(),
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      builder: (context, child) {
                        return Theme(
                          data: Theme.of(context).copyWith(
                            colorScheme: const ColorScheme.dark(
                              primary: _accent,
                              onPrimary: Colors.black,
                              surface: _bg,
                              onSurface: Colors.white,
                            ), dialogTheme: DialogThemeData(backgroundColor: _bg),
                          ),
                          child: child!,
                        );
                      },
                    );
                    if (picked != null) {
                      setModal(() {
                        deadline = DateTime(
                          picked.year,
                          picked.month,
                          picked.day,
                          23,
                          59,
                          59,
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
                      color: _bg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: deadline == null
                            ? _amber.withValues(alpha: .5)
                            : Colors.white12,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_today,
                          color: deadline == null ? _amber : _accent,
                          size: 20,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          deadline == null
                              ? 'SELECT DEADLINE *'
                              : '${deadline!.day}/${deadline!.month}/${deadline!.year}',
                          style: TextStyle(
                            color: deadline == null ? _amber : Colors.white,
                            fontSize: 14,
                          ),
                        ),
                        const Spacer(),
                        const Icon(Icons.edit, color: Colors.white24, size: 16),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 24),
                Text(
                  'TARGET AUDIENCE',
                  style: GoogleFonts.orbitron(
                    color: Colors.white54,
                    fontSize: 10,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: ['All', 'Batch', 'Members'].map((t) {
                    final selected = targetType == t;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(t, style: const TextStyle(fontSize: 12)),
                        selected: selected,
                        onSelected: (v) => setModal(() => targetType = t),
                        backgroundColor: _bg,
                        selectedColor: _accent.withValues(alpha: .2),
                        labelStyle: TextStyle(
                          color: selected ? _accent : Colors.white38,
                        ),
                        side: BorderSide(
                          color: selected ? _accent : Colors.white10,
                        ),
                      ),
                    );
                  }).toList(),
                ),

                if (targetType == 'Batch') ...[
                  const SizedBox(height: 16),
                  StreamBuilder<QuerySnapshot>(
                    stream: _db
                        .collection('organizations')
                        .doc(_orgName)
                        .collection('batches')
                        .snapshots(),
                    builder: (ctx, snap) {
                      if (!snap.hasData) {
                        return const LinearProgressIndicator(color: _amber);
                      }
                      final batches = snap.data!.docs;
                      if (batches.isEmpty) {
                        return const Text(
                          'No batches found',
                          style: TextStyle(color: _amber, fontSize: 12),
                        );
                      }
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: _bg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _amber.withValues(alpha: .3),
                          ),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: selectedBatch,
                            hint: const Text(
                              'Select Batch',
                              style: TextStyle(
                                color: Colors.white38,
                                fontSize: 13,
                              ),
                            ),
                            dropdownColor: _card,
                            isExpanded: true,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                            ),
                            items: batches
                                .map(
                                  (d) => DropdownMenuItem(
                                    value: d['name'] as String,
                                    child: Text(d['name']),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) => setModal(() => selectedBatch = v),
                          ),
                        ),
                      );
                    },
                  ),
                ],

                if (targetType == 'Members') ...[
                  const SizedBox(height: 16),
                  _modalField(
                    memberSearchCtrl,
                    'Search Members...',
                    Icons.search,
                    onChanged: (v) => setModal(() => memberSearchQuery = v),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 180),
                    decoration: BoxDecoration(
                      color: _bg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: StreamBuilder<QuerySnapshot>(
                      stream: _db
                          .collection('users')
                          .where('guildName', isEqualTo: _orgName)
                          .snapshots(),
                      builder: (ctx, snap) {
                        if (!snap.hasData) {
                          return const ShimmerSkeleton(
                            width: double.infinity,
                            height: 100,
                            borderRadius: 14,
                          );
                        }
                        final members = snap.data!.docs.where((d) {
                          final name = (d['codename'] as String? ?? '')
                              .toLowerCase();
                          return name.contains(memberSearchQuery.toLowerCase());
                        }).toList();

                        return ListView.builder(
                          shrinkWrap: true,
                          itemCount: members.length,
                          itemBuilder: (ctx, i) {
                            final d = members[i];
                            final id = d.id;
                            final name = d['codename'] ?? 'Unknown';
                            final isSel = selectedMemberIds.contains(id);
                            return CheckboxListTile(
                              title: Text(
                                name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                ),
                              ),
                              value: isSel,
                              activeColor: _accent,
                              onChanged: (v) => setModal(() {
                                if (v == true) {
                                  selectedMemberIds.add(id);
                                } else {
                                  selectedMemberIds.remove(id);
                                }
                              }),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],

                // ── Focus Time Slider ─────
                AnimatedSize(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                  child: isFocus
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 24),
                            Text(
                              'FOCUS DURATION: $focusMinutes MIN',
                              style: GoogleFonts.orbitron(
                                color: _green,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Slider(
                              value: focusMinutes.toDouble(),
                              min: 5,
                              max: 120,
                              divisions: 23,
                              activeColor: _green,
                              inactiveColor: Colors.white10,
                              label: '$focusMinutes min',
                              onChanged: (v) =>
                                  setModal(() => focusMinutes = v.round()),
                            ),
                          ],
                        )
                      : const SizedBox.shrink(),
                ),

                // ── Geo section animates in when Movement selected ─────
                AnimatedSize(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                  child: isMovement
                      ? AdminGeoSection(
                          latCtrl: latCtrl,
                          lngCtrl: lngCtrl,
                          radiusCtrl: radiusCtrl,
                        )
                      : const SizedBox.shrink(),
                ),

                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: deploying ? null : deploy,
                    child: deploying
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text(
                            'BROADCAST MISSION',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.5,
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

  // ─── Add Batch Modal ─────────────────────────────────────────────────────

  Future<void> _showAddBatchModal() async {
    if (_orgName.isEmpty) {
      _snack('Organization name not found in your profile.');
      return;
    }
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          Future<void> save() async {
            final name = nameCtrl.text.trim();
            if (name.isEmpty) return;
            setModal(() => saving = true);

            await _db
                .collection('organizations')
                .doc(_orgName)
                .collection('batches')
                .add({
                  'name': name,
                  'description': descCtrl.text.trim(),
                  'createdAt': Timestamp.now(),
                  'createdBy': _auth.currentUser?.uid ?? '',
                });

            if (ctx.mounted) Navigator.pop(ctx);
            _snack('✅ Batch "$name" created successfully!');
          }

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              left: 24,
              right: 24,
              top: 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'CREATE NEW BATCH',
                  style: GoogleFonts.orbitron(
                    color: _amber,
                    fontSize: 13,
                    letterSpacing: 2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Batches group students for targeted actions',
                  style: TextStyle(color: Colors.white38, fontSize: 12),
                ),
                const SizedBox(height: 24),
                _modalField(
                  nameCtrl,
                  'Batch Name (e.g. CS-2024-A)',
                  Icons.folder_special_rounded,
                  color: _amber,
                ),
                const SizedBox(height: 16),
                _modalField(
                  descCtrl,
                  'Description (optional)',
                  Icons.notes_rounded,
                  color: _amber,
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _amber,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: saving ? null : save,
                    child: saving
                        ? const CircularProgressIndicator(color: Colors.white)
                        : Text(
                            'CREATE BATCH',
                            style: GoogleFonts.orbitron(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              letterSpacing: 1.5,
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

  Widget _modalField(
    TextEditingController ctrl,
    String hint,
    IconData icon, {
    TextInputType? keyboard,
    Color color = _accent,
    ValueChanged<String>? onChanged,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: keyboard,
      onChanged: onChanged,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white24, fontSize: 13),
        prefixIcon: Icon(icon, color: color.withValues(alpha: .5), size: 18),
        filled: true,
        fillColor: _bg,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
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
          borderSide: BorderSide(color: color, width: 1.6),
        ),
      ),
    );
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_loadingProfile) {
      return const Scaffold(backgroundColor: _bg, body: DashboardSkeleton());
    }

    final isDesktop = MediaQuery.of(context).size.width > 900;

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Row(
          children: [
            if (isDesktop) _buildSidebar(),
            Expanded(
              child: Column(
                children: [
                  _buildTopBar(showOrg: !isDesktop),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Center(
                        child: Container(
                          constraints: BoxConstraints(
                            maxWidth: isDesktop ? 1000 : double.infinity,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildStatsRow(),
                              const SizedBox(height: 32),
                              const SizedBox(height: 32),
                              _sectionHeader('QUICK ACTIONS'),
                              const SizedBox(height: 16),
                              _buildActionCards(),
                              const SizedBox(height: 32),
                              const SizedBox(height: 32),
                              _buildBatchSectionHeader(),
                              const SizedBox(height: 16),
                              _buildBatchList(),
                              const SizedBox(height: 40),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebar() {
    return Container(
      width: 260,
      decoration: const BoxDecoration(
        color: _card,
        border: Border(right: BorderSide(color: Colors.white10)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 40),
          _buildLogo(),
          const SizedBox(height: 40),
          _sidebarItem(Icons.dashboard_rounded, 'Dashboard', active: true),
          _sidebarItem(
            Icons.people_alt_rounded,
            'Members',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => GuildMembersScreen(orgName: _orgName),
              ),
            ),
          ),
          _sidebarItem(
            Icons.rocket_launch_rounded,
            'Deploy',
            onTap: _showDeployModal,
          ),
          _sidebarItem(
            Icons.manage_accounts_rounded,
            'Manage Quests',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ManageDeployedQuestsScreen(orgName: _orgName),
              ),
            ),
          ),
          _sidebarItem(
            Icons.folder_special_rounded,
            'Batches',
            onTap: _showAddBatchModal,
          ),
          _sidebarItem(Icons.analytics_rounded, 'Analytics'),
          const Spacer(),
          _sidebarItem(
            Icons.logout_rounded,
            'Sign Out',
            color: _danger,
            onTap: _signOut,
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _sidebarItem(
    IconData icon,
    String label, {
    bool active = false,
    Color? color,
    VoidCallback? onTap,
  }) {
    return ListTile(
      onTap: onTap,
      leading: Icon(
        icon,
        color: active ? _accent : (color ?? Colors.white38),
        size: 20,
      ),
      title: Text(
        label,
        style: TextStyle(
          color: active ? Colors.white : (color ?? Colors.white38),
          fontSize: 14,
          fontWeight: active ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      selected: active,
      selectedTileColor: _accent.withValues(alpha: .1),
    );
  }

  Widget _buildLogo() {
    return Column(
      children: [
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: _accent.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _accent.withValues(alpha: .2)),
          ),
          child: const Icon(Icons.shield_rounded, color: _accent, size: 30),
        ),
        const SizedBox(height: 12),
        Text(
          'QUESTLIFT',
          style: GoogleFonts.orbitron(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
          ),
        ),
      ],
    );
  }

  Widget _buildTopBar({required bool showOrg}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ADMIN COMMAND CENTER',
                  style: GoogleFonts.orbitron(
                    color: _accent,
                    fontSize: 10,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Welcome, $_codename',
                  style: GoogleFonts.orbitron(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (showOrg && _orgName.isNotEmpty)
                  Text(
                    _orgName,
                    style: const TextStyle(color: Colors.white38, fontSize: 12),
                  ),
              ],
            ),
          ),
          if (MediaQuery.of(context).size.width <= 900)
            PopupMenuButton<String>(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white10,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white24),
                ),
                child: const Icon(
                  Icons.settings_rounded,
                  color: Colors.white70,
                  size: 20,
                ),
              ),
              color: _card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Colors.white12),
              ),
              onSelected: (value) {
                if (value == 'settings') {
                  // Navigate to SettingsScreen
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  );
                } else if (value == 'logout') {
                  _signOut();
                }
              },
              itemBuilder: (BuildContext context) => [
                const PopupMenuItem<String>(
                  value: 'settings',
                  child: Row(
                    children: [
                      Icon(
                        Icons.person_outline_rounded,
                        color: Colors.white70,
                        size: 20,
                      ),
                      SizedBox(width: 12),
                      Text(
                        'Profile Settings',
                        style: TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ),
                const PopupMenuDivider(height: 1),
                const PopupMenuItem<String>(
                  value: 'logout',
                  child: Row(
                    children: [
                      Icon(
                        Icons.power_settings_new_rounded,
                        color: _danger,
                        size: 20,
                      ),
                      SizedBox(width: 12),
                      Text('Log Out', style: TextStyle(color: _danger)),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildStatsRow() {
    return Row(
      children: [
        Expanded(
          child: _LiveStatCard(
            label: 'GUILD XP',
            icon: Icons.bolt_rounded,
            color: _accent,
            future: _fetchGuildXP(),
            formatter: (v) =>
                v >= 1000 ? '${(v / 1000).toStringAsFixed(1)}k' : '$v',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _LiveStreamStatCard(
            label: 'USERS',
            icon: Icons.people_alt_rounded,
            color: _green,
            onTap: _showMembersOverlay,
            stream: _db
                .collection('users')
                .where('guildName', isEqualTo: _orgName)
                .snapshots()
                .map((s) => s.size),
            formatter: (v) => '$v',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _LiveStatCard(
            label: 'BATCHES',
            icon: Icons.folder_special_rounded,
            color: _amber,
            future: _fetchBatchCount(),
            formatter: (v) => '$v',
          ),
        ),
      ],
    );
  }

  Widget _buildActionCards() {
    return Column(
      children: [
        _ActionCard(
          title: 'Manage Guild Members',
          subtitle: 'View progress, promote or remote-lock members',
          icon: Icons.people_alt_rounded,
          color: _accent,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => GuildMembersScreen(orgName: _orgName),
            ),
          ),
        ),
        const SizedBox(height: 14),
        _ActionCard(
          title: 'Deploy Global Quests',
          subtitle: 'Broadcast missions to all members',
          icon: Icons.rocket_launch_rounded,
          color: _green,
          onTap: _showDeployModal,
        ),
        const SizedBox(height: 14),
        _ActionCard(
          title: 'Manage Deployed Quests',
          subtitle: 'View, edit and delete the deployed quests',
          icon: Icons.assignment_turned_in_rounded,
          color: Colors.blueAccent,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ManageDeployedQuestsScreen(orgName: _orgName),
            ),
          ),
        ),
        const SizedBox(height: 14),
        _ActionCard(
          title: 'Manage App Blacklist',
          subtitle: 'Block distracting apps org-wide during focus',
          icon: Icons.block_rounded,
          color: _danger,
          onTap: _showBlacklistModal,
        ),
        const SizedBox(height: 14),
        _ActionCard(
          title: 'Add New Batch',
          subtitle: 'Group students for targeted actions and bulk locking',
          icon: Icons.folder_special_rounded,
          color: _amber,
          onTap: _showAddBatchModal,
        ),
        const SizedBox(height: 14),
        _ActionCard(
          title: 'Security Logs',
          subtitle: 'Identity sync audit and access logs',
          icon: Icons.security_rounded,
          color: const Color(0xFF6B7280),
          onTap: () => _snack('Security logs coming soon'),
        ),
      ],
    );
  }

  // ─── App Blacklist Modal ──────────────────────────────────────────────────

  Future<void> _showBlacklistModal() async {
    if (_orgName.isEmpty) {
      _snack('Organisation not loaded yet');
      return;
    }

    // Load existing blacklist from the new path
    final configDoc = await _db
        .collection('organizations')
        .doc(_orgName)
        .collection('config')
        .doc('activeBlocklist')
        .get();

    final existing = (configDoc.data()?['packages'] as List<dynamic>? ?? [])
        .cast<String>();

    if (!mounted) return;
    final selectedPkgs = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => DistractionAppsSheet(initialSelectedPkgs: existing),
    );

    if (selectedPkgs == null) return;
    if (!mounted) return;

    // Show 'Syncing...' indicator
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: _danger),
            SizedBox(height: 16),
            Text(
              'Syncing...',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );

    await _db
        .collection('organizations')
        .doc(_orgName)
        .collection('config')
        .doc('activeBlocklist')
        .set({'packages': selectedPkgs}, SetOptions(merge: true));

    if (mounted) Navigator.pop(context); // close syncing dialog
    _snack(
      '🚫 Blacklist updated (\${selectedPkgs.length} apps blocked org-wide)',
    );
  }

  // ─── Batch Management Section ─────────────────────────────────────────────

  Widget _buildBatchSectionHeader() {
    return Row(
      children: [
        Flexible(
          child: Text(
            'BATCH CONTROL PANEL',
            style: GoogleFonts.orbitron(
              color: Colors.white38,
              fontSize: 10,
              letterSpacing: 1.5,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: _showAddBatchModal,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [_amber, _amber.withValues(alpha: .7)],
              ),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: _amber.withValues(alpha: .3),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.add_rounded, color: Colors.white, size: 15),
                const SizedBox(width: 5),
                Text(
                  'ADD BATCH',
                  style: GoogleFonts.orbitron(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBatchList() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('organizations')
          .doc(_orgName)
          .collection('batches')
          .snapshots(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(color: _amber),
            ),
          );
        }

        final batches = snap.data?.docs ?? [];

        if (batches.isEmpty) {
          return _EmptyBatchState(onCreateTap: _showAddBatchModal);
        }

        return Column(
          children: batches.map((doc) {
            final d = doc.data() as Map<String, dynamic>;
            final name = d['name'] as String? ?? doc.id;
            final desc = d['description'] as String? ?? '';
            final meetingMode = d['meetingModeActive'] as bool? ?? false;
            return _BatchControlCard(
              key: ValueKey(doc.id),
              batchId: doc.id,
              batchName: name,
              description: desc,
              meetingMode: meetingMode,
              orgName: _orgName,
              db: _db,
              onLockAll: () => _lockAllInBatch(name),
              onReleaseAll: () => _releaseAllInBatch(name),
              onDelete: () => _deleteBatch(doc.id, name),
              onEdit: _showEditBatchModal,
              onAddMembers: _showAddMembersToBatchModal,
            );
          }).toList(),
        );
      },
    );
  }

  Future<void> _releaseAllInBatch(String batchName) async {
    final snap = await _db
        .collection('users')
        .where('guildName', isEqualTo: _orgName)
        .where('batchName', isEqualTo: batchName)
        .where('isRemoteLocked', isEqualTo: true)
        .get();

    if (snap.docs.isEmpty) return;

    final writeBatch = _db.batch();
    for (final doc in snap.docs) {
      writeBatch.update(doc.reference, {
        'isRemoteLocked': false,
        'remoteLockedApps': FieldValue.delete(),
      });
    }
    await writeBatch.commit();
    _snack('🔓 Released ${snap.docs.length} member(s) in "$batchName"');
  }

  Future<void> _lockAllInBatch(String batchName) async {
    final snap = await _db
        .collection('users')
        .where('guildName', isEqualTo: _orgName)
        .where('batchName', isEqualTo: batchName)
        .get();

    if (snap.docs.isEmpty) {
      _snack('No members found in "$batchName"');
      return;
    }

    // Presence Filter
    List<String> presentNames = [];
    List<String> absentNames = [];
    List<DocumentSnapshot> presentDocs = [];

    for (var doc in snap.docs) {
      final data = doc.data();
      final isAtGuild = data['isAtGuild'] == true;
      final name = data['codename'] ?? 'Unknown';

      if (isAtGuild) {
        presentNames.add(name);
        presentDocs.add(doc);
      } else {
        absentNames.add(name);
      }
    }

    if (presentDocs.isEmpty) {
      _snack('All members are currently absent. Cannot lock.', isError: true);
      return;
    }

    if (!mounted) return;
    // Confirmation Dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Confirm Lock',
          style: GoogleFonts.orbitron(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Present: ${presentNames.isEmpty ? 'None' : presentNames.join(', ')}',
              style: const TextStyle(color: _green),
            ),
            const SizedBox(height: 8),
            Text(
              'Absent: ${absentNames.isEmpty ? 'None' : absentNames.join(', ')}',
              style: const TextStyle(color: _danger),
            ),
            const SizedBox(height: 16),
            const Text(
              'Do you want to lock devices for present members only?',
              style: TextStyle(color: Colors.white),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Colors.white38),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Lock Present'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    if (!mounted) return;

    final selectedApps = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => const DistractionAppsSheet(),
    );
    if (selectedApps == null || selectedApps.isEmpty) return;

    final writeBatch = _db.batch();
    for (final doc in presentDocs) {
      writeBatch.update(doc.reference, {
        'isRemoteLocked': true,
        'remoteLockedApps': selectedApps,
      });
    }
    await writeBatch.commit();

    _snack(
      '🔒 Locked ${presentDocs.length} member(s) in "$batchName"',
      isError: true,
    );
  }

  Future<void> _deleteBatch(String batchId, String batchName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: const Icon(Icons.delete_rounded, color: _danger, size: 30),
        title: Text(
          'Delete "$batchName"?',
          style: GoogleFonts.orbitron(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
          textAlign: TextAlign.center,
        ),
        content: const Text(
          'Students in this batch will remain; only the batch definition will be deleted.',
          style: TextStyle(color: Colors.white54, fontSize: 13, height: 1.5),
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Colors.white38),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _danger,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _db
        .collection('organizations')
        .doc(_orgName)
        .collection('batches')
        .doc(batchId)
        .delete();
    _snack('Batch "$batchName" deleted.');
  }

  Future<int> _fetchGuildXP() async {
    if (_orgName.isEmpty) return 0;
    final snap = await _db
        .collection('users')
        .where('guildName', isEqualTo: _orgName)
        .get();
    int total = 0;
    for (final d in snap.docs) {
      total += (d.data()['xp'] as num? ?? 0).toInt();
    }
    return total;
  }

  Future<int> _fetchBatchCount() async {
    if (_orgName.isEmpty) return 0;
    final snap = await _db
        .collection('organizations')
        .doc(_orgName)
        .collection('batches')
        .count()
        .get();
    return snap.count ?? 0;
  }

  bool _isMentor(String? role) {
    if (role == null) return false;
    const mentors = ['faculty', 'coach', 'manager', 'admin'];
    return mentors.contains(role.toLowerCase());
  }

  Future<void> _showMembersOverlay() async {
    if (_orgName.isEmpty) return;
    String filter = 'All';
    await showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Members',
      barrierColor: Colors.black.withValues(alpha: .8),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (ctx, anim1, anim2) {
        return Material(
          type: MaterialType.transparency,
          child: StatefulBuilder(
            builder: (ctx, setModalState) {
              return Center(
                child: Container(
                  width:
                      MediaQuery.of(ctx).size.width *
                      (MediaQuery.of(ctx).size.width > 900 ? 0.6 : 0.9),
                  height: MediaQuery.of(ctx).size.height * 0.8,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: _bg.withValues(alpha: .9),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .15),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: _accent.withValues(alpha: .1),
                        blurRadius: 40,
                        spreadRadius: 10,
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                          child: Container(color: Colors.transparent),
                        ),
                      ),
                      Column(
                        children: [
                          // Header Section
                          Padding(
                            padding: const EdgeInsets.all(28),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: _green.withValues(alpha: .15),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: _green.withValues(alpha: .3),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.people_alt_rounded,
                                    color: _green,
                                    size: 26,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'ORGANIZATION MEMBERS',
                                        style: GoogleFonts.orbitron(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 1.5,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _orgName,
                                        style: GoogleFonts.orbitron(
                                          color: _green,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 1,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  icon: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: .05,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close_rounded,
                                      color: Colors.white38,
                                      size: 18,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Filter Section
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 28),
                            child: Row(
                              children: [
                                _filterChip(
                                  'All',
                                  filter == 'All',
                                  () => setModalState(() => filter = 'All'),
                                ),
                                const SizedBox(width: 8),
                                _filterChip(
                                  'Admins',
                                  filter == 'Admin',
                                  () => setModalState(() => filter = 'Admin'),
                                ),
                                const SizedBox(width: 8),
                                _filterChip(
                                  'Members',
                                  filter == 'Member',
                                  () => setModalState(() => filter = 'Member'),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 20),

                          // Members List
                          Expanded(
                            child: StreamBuilder<QuerySnapshot>(
                              stream: _db
                                  .collection('users')
                                  .where('guildName', isEqualTo: _orgName)
                                  .snapshots(),
                              builder: (ctx, snap) {
                                if (!snap.hasData) {
                                  return const Center(
                                    child: CircularProgressIndicator(
                                      color: _green,
                                      strokeWidth: 2,
                                    ),
                                  );
                                }
                                var docs = snap.data!.docs;
                                if (filter == 'Admin') {
                                  docs = docs
                                      .where(
                                        (d) => _isMentor(
                                          (d.data() as Map)['role']?.toString(),
                                        ),
                                      )
                                      .toList();
                                } else if (filter == 'Member') {
                                  docs = docs
                                      .where(
                                        (d) => !_isMentor(
                                          (d.data() as Map)['role']?.toString(),
                                        ),
                                      )
                                      .toList();
                                }

                                if (docs.isEmpty) {
                                  return Center(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Icon(
                                          Icons.person_off_rounded,
                                          color: Colors.white10,
                                          size: 48,
                                        ),
                                        const SizedBox(height: 16),
                                        Text(
                                          'No ${filter == 'All' ? '' : filter.toLowerCase()}s found',
                                          style: GoogleFonts.orbitron(
                                            color: Colors.white24,
                                            fontSize: 12,
                                            letterSpacing: 1,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }

                                return ListView.builder(
                                  physics: const BouncingScrollPhysics(),
                                  padding: const EdgeInsets.fromLTRB(
                                    28,
                                    0,
                                    28,
                                    28,
                                  ),
                                  itemCount: docs.length,
                                  itemBuilder: (ctx, i) {
                                    final d =
                                        docs[i].data() as Map<String, dynamic>;
                                    final mentor = _isMentor(
                                      d['role']?.toString(),
                                    );
                                    final color = mentor ? _accent : _green;

                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 12),
                                      padding: const EdgeInsets.all(18),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: .03,
                                        ),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: Colors.white.withValues(
                                            alpha: .05,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                              color: color.withValues(
                                                alpha: .1,
                                              ),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: color.withValues(
                                                  alpha: .2,
                                                ),
                                              ),
                                            ),
                                            child: Icon(
                                              mentor
                                                  ? Icons.bolt_rounded
                                                  : Icons.person_rounded,
                                              color: color,
                                              size: 20,
                                            ),
                                          ),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  d['codename'] ?? 'Unknown',
                                                  style: GoogleFonts.orbitron(
                                                    color: Colors.white,
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.bold,
                                                    letterSpacing: 0.5,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  d['email'] ?? '',
                                                  style: const TextStyle(
                                                    color: Colors.white38,
                                                    fontSize: 11,
                                                    letterSpacing: 0.5,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Column(
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 5,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: color.withValues(
                                                    alpha: .1,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color: color.withValues(
                                                      alpha: .2,
                                                    ),
                                                  ),
                                                ),
                                                child: Text(
                                                  mentor
                                                      ? 'MENTOR'
                                                      : 'LEARNER',
                                                  style: GoogleFonts.orbitron(
                                                    color: color,
                                                    fontSize: 8,
                                                    fontWeight: FontWeight.w900,
                                                    letterSpacing: 1.5,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Row(
                                                children: [
                                                  Container(
                                                    width: 6,
                                                    height: 6,
                                                    decoration: BoxDecoration(
                                                      color:
                                                          (d['isAtGuild'] ==
                                                                  true)
                                                              ? Colors
                                                                  .greenAccent
                                                              : Colors
                                                                  .redAccent,
                                                      shape: BoxShape.circle,
                                                      boxShadow: [
                                                        if (d['isAtGuild'] ==
                                                            true)
                                                          BoxShadow(
                                                            color: Colors
                                                                .greenAccent
                                                                .withValues(
                                                                  alpha: .5,
                                                                ),
                                                            blurRadius: 4,
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    (d['isAtGuild'] == true)
                                                        ? 'PRESENT'
                                                        : 'ABSENT',
                                                    style: GoogleFonts.orbitron(
                                                      color:
                                                          (d['isAtGuild'] ==
                                                                  true)
                                                              ? Colors
                                                                  .greenAccent
                                                              : Colors
                                                                  .redAccent,
                                                      fontSize: 7,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }


  Widget _sectionHeader(String title) {
    return Text(
      title,
      style: GoogleFonts.orbitron(
        color: Colors.white38,
        fontSize: 10,
        letterSpacing: 2,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Future<void> _showEditBatchModal(
    String batchId,
    String curName,
    String curDesc,
  ) async {
    final nameCtrl = TextEditingController(text: curName);
    final descCtrl = TextEditingController(text: curDesc);
    bool saving = false;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _card,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              left: 24,
              right: 24,
              top: 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'EDIT BATCH',
                  style: GoogleFonts.orbitron(
                    color: _amber,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                _modalField(
                  nameCtrl,
                  'Name',
                  Icons.folder_special_rounded,
                  color: _amber,
                ),
                const SizedBox(height: 16),
                _modalField(
                  descCtrl,
                  'Description',
                  Icons.notes_rounded,
                  color: _amber,
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: _amber),
                    onPressed: saving
                        ? null
                        : () async {
                            setModal(() => saving = true);
                            await _db
                                .collection('organizations')
                                .doc(_orgName)
                                .collection('batches')
                                .doc(batchId)
                                .update({
                                  'name': nameCtrl.text.trim(),
                                  'description': descCtrl.text.trim(),
                                });
                            if (ctx.mounted) Navigator.pop(ctx);
                            _snack('Batch updated');
                          },
                    child: saving
                        ? const CircularProgressIndicator()
                        : const Text('UPDATE BATCH'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showAddMembersToBatchModal(String batchName) async {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            GuildMembersScreen(orgName: _orgName, assignToBatch: batchName),
      ),
    );
    _snack('Select members and assign them to $batchName in the next screen');
  }

  Widget _filterChip(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: active ? _green.withValues(alpha: .2) : Colors.white12,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: GoogleFonts.orbitron(
            color: active ? _green : Colors.white38,
            fontSize: 9,
          ),
        ),
      ),
    );
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: TextStyle(color: isError ? _danger : Colors.white70),
        ),
        backgroundColor: _card,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  BATCH CONTROL CARD
// ─────────────────────────────────────────────────────────────────────────────

class _BatchControlCard extends StatefulWidget {
  final String batchId;
  final String batchName;
  final String description;
  final bool meetingMode;
  final String orgName;
  final FirebaseFirestore db;
  final VoidCallback onLockAll;
  final VoidCallback onReleaseAll;
  final VoidCallback onDelete;
  final Function(String, String, String) onEdit;
  final Function(String) onAddMembers;

  const _BatchControlCard({
    super.key,
    required this.batchId,
    required this.batchName,
    required this.description,
    required this.meetingMode,
    required this.orgName,
    required this.db,
    required this.onLockAll,
    required this.onReleaseAll,
    required this.onDelete,
    required this.onEdit,
    required this.onAddMembers,
  });

  @override
  State<_BatchControlCard> createState() => _BatchControlCardState();
}

class _BatchControlCardState extends State<_BatchControlCard> {
  int _memberCount = 0;
  int _lockedCount = 0;
  bool _loading = true;
  bool _togglingMeeting = false;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    final snap = await widget.db
        .collection('users')
        .where('guildName', isEqualTo: widget.orgName)
        .where('batchName', isEqualTo: widget.batchName)
        .get();
    final locked = snap.docs
        .where((d) => (d.data()['isRemoteLocked'] as bool?) == true)
        .length;
    if (mounted) {
      setState(() {
        _memberCount = snap.docs.length;
        _lockedCount = locked;
        _loading = false;
      });
    }
  }

  Future<void> _toggleMeetingMode(bool value) async {
    if (!value) {
      // Deactivating Meeting Mode
      setState(() => _togglingMeeting = true);
      try {
        await widget.db
            .collection('organizations')
            .doc(widget.orgName)
            .collection('batches')
            .doc(widget.batchId)
            .update({'meetingModeActive': false});

        final snap = await widget.db
            .collection('users')
            .where('guildName', isEqualTo: widget.orgName)
            .where('batchName', isEqualTo: widget.batchName)
            .get();

        final batch = widget.db.batch();
        for (final doc in snap.docs) {
          batch.update(doc.reference, {'meetingModeActive': false});
        }
        await batch.commit();
      } catch (e) {
        debugPrint('Error toggling meeting mode: $e');
      } finally {
        if (mounted) setState(() => _togglingMeeting = false);
      }
      return;
    }

    // ACTIVATE flow -> verify presence
    setState(() => _togglingMeeting = true);
    final snap = await widget.db
        .collection('users')
        .where('guildName', isEqualTo: widget.orgName)
        .where('batchName', isEqualTo: widget.batchName)
        .get();

    if (mounted) setState(() => _togglingMeeting = false);

    List<Map<String, dynamic>> presentMembers = [];
    List<Map<String, dynamic>> absentMembers = [];

    for (var doc in snap.docs) {
      final data = doc.data();
      final isAtGuild = data['isAtGuild'] == true;
      final name = data['codename'] ?? 'Unknown';

      if (isAtGuild) {
        presentMembers.add({'id': doc.id, 'name': name, 'selected': true});
      } else {
        absentMembers.add({'id': doc.id, 'name': name});
      }
    }

    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final selectedCount = presentMembers
                .where((m) => m['selected'] == true)
                .length;
            final canActivate = presentMembers.isNotEmpty;

            return AlertDialog(
              backgroundColor: const Color(0xFF1A1230),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Text(
                'Presence Verification',
                style: GoogleFonts.orbitron(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      canActivate
                          ? 'The following $selectedCount members are detected at the Guild. Activate Meeting Mode for them?'
                          : 'No members detected at Guild location. Action Denied.',
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    if (presentMembers.isNotEmpty) ...[
                      const Text(
                        'Present Members ✅',
                        style: TextStyle(
                          color: Colors.greenAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 150),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: presentMembers.length,
                          itemBuilder: (ctx, i) {
                            final m = presentMembers[i];
                            return CheckboxListTile(
                              value: m['selected'],
                              onChanged: (val) {
                                setDialogState(() => m['selected'] = val);
                              },
                              title: Text(
                                m['name'],
                                style: const TextStyle(color: Colors.white),
                              ),
                              activeColor: Colors.purpleAccent,
                              controlAffinity: ListTileControlAffinity.leading,
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (absentMembers.isNotEmpty) ...[
                      const Text(
                        'Absent Members ❌',
                        style: TextStyle(
                          color: Colors.redAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 100),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: absentMembers.length,
                          itemBuilder: (ctx, i) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 4,
                                horizontal: 8,
                              ),
                              child: Text(
                                absentMembers[i]['name'],
                                style: const TextStyle(color: Colors.white54),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(color: Colors.white38),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: canActivate && selectedCount > 0
                        ? Colors.purpleAccent
                        : Colors.grey,
                  ),
                  onPressed: (canActivate && selectedCount > 0)
                      ? () => Navigator.pop(ctx, true)
                      : null,
                  child: const Text(
                    'Yes, Activate',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed == true) {
      if (!mounted) return;
      setState(() => _togglingMeeting = true);
      try {
        final batch = widget.db.batch();
        // Update batch doc to indicate meeting mode is on
        batch.update(
          widget.db
              .collection('organizations')
              .doc(widget.orgName)
              .collection('batches')
              .doc(widget.batchId),
          {'meetingModeActive': true},
        );

        // Update selected users
        for (final m in presentMembers.where((m) => m['selected'] == true)) {
          final userRef = widget.db.collection('users').doc(m['id']);
          batch.update(userRef, {'meetingModeActive': true});
        }
        await batch.commit();
      } catch (e) {
        debugPrint('Error toggling meeting mode: $e');
      } finally {
        if (mounted) setState(() => _togglingMeeting = false);
      }
    }
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .15),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: .3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 14),
              const SizedBox(width: 8),
              Text(
                label,
                style: GoogleFonts.orbitron(
                  color: color,
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allLocked =
        !_loading && _memberCount > 0 && _lockedCount == _memberCount;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: allLocked
              ? _danger.withValues(alpha: .4)
              : _amber.withValues(alpha: .2),
        ),
        boxShadow: [
          BoxShadow(
            color: allLocked
                ? _danger.withValues(alpha: .06)
                : _amber.withValues(alpha: .05),
            blurRadius: 16,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _amber.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _amber.withValues(alpha: .25)),
                  ),
                  child: const Icon(
                    Icons.folder_special_rounded,
                    color: _amber,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.batchName,
                        style: GoogleFonts.orbitron(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (widget.description.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          widget.description,
                          style: const TextStyle(
                            color: Colors.white38,
                            fontSize: 11,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  onPressed: widget.onDelete,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: _danger.withValues(alpha: .5),
                    size: 18,
                  ),
                ),
              ],
            ),
          ),

          // Stats
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
            child: Row(
              children: [
                _BatchStat(
                  label: 'MEMBERS',
                  value: _loading ? '—' : '$_memberCount',
                  color: _accent,
                ),
                const SizedBox(width: 20),
                _BatchStat(
                  label: 'LOCKED',
                  value: _loading ? '—' : '$_lockedCount',
                  color: _lockedCount > 0 ? _danger : Colors.white38,
                ),
                const SizedBox(width: 20),
                _BatchStat(
                  label: 'FREE',
                  value: _loading ? '—' : '${_memberCount - _lockedCount}',
                  color: _green,
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Actions Row
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                _actionButton(
                  icon: Icons.edit_rounded,
                  label: 'EDIT',
                  color: _amber,
                  onTap: () => widget.onEdit(
                    widget.batchId,
                    widget.batchName,
                    widget.description,
                  ),
                ),
                const SizedBox(width: 10),
                _actionButton(
                  icon: Icons.person_add_rounded,
                  label: 'ADD MEMBERS',
                  color: _green,
                  onTap: () => widget.onAddMembers(widget.batchName),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Meeting Mode Toggle
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: widget.meetingMode
                    ? Colors.purple.withValues(alpha: .15)
                    : Colors.white.withValues(alpha: .03),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: widget.meetingMode
                      ? Colors.purple.withValues(alpha: .4)
                      : Colors.white10,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.groups_3_rounded,
                    color: widget.meetingMode
                        ? Colors.purpleAccent
                        : Colors.white38,
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'MEETING MODE',
                      style: GoogleFonts.orbitron(
                        color: widget.meetingMode
                            ? Colors.purpleAccent
                            : Colors.white38,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                  if (_togglingMeeting)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.purpleAccent,
                      ),
                    )
                  else
                    Switch(
                      value: widget.meetingMode,
                      activeThumbColor: Colors.purpleAccent,
                      activeTrackColor: Colors.purple.withValues(alpha: .3),
                      inactiveThumbColor: Colors.white38,
                      inactiveTrackColor: Colors.transparent,
                      onChanged: _toggleMeetingMode,
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // LOCK ALL
          Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Colors.white10)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Row(
              children: [
                if (allLocked)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _danger.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _danger.withValues(alpha: .3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.lock_rounded,
                          color: _danger,
                          size: 11,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'ALL LOCKED',
                          style: GoogleFonts.orbitron(
                            color: _danger,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Text(
                    _memberCount == 0
                        ? 'No members assigned yet'
                        : '${_memberCount - _lockedCount} member(s) active',
                    style: const TextStyle(color: Colors.white38, fontSize: 11),
                  ),
                const Spacer(),
                GestureDetector(
                  onTap: _memberCount == 0
                      ? null
                      : (_lockedCount > 0
                            ? widget.onReleaseAll
                            : widget.onLockAll),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: _memberCount == 0
                          ? const LinearGradient(
                              colors: [Colors.white12, Colors.white10],
                            )
                          : LinearGradient(
                              colors: [_danger, _danger.withValues(alpha: .7)],
                            ),
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: _memberCount > 0
                          ? [
                              BoxShadow(
                                color: _danger.withValues(alpha: .3),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ]
                          : [],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _lockedCount > 0
                              ? Icons.lock_open_rounded
                              : Icons.lock_rounded,
                          color: _memberCount == 0
                              ? Colors.white24
                              : Colors.white,
                          size: 13,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _lockedCount > 0 ? 'RELEASE ALL' : 'LOCK ALL',
                          style: GoogleFonts.orbitron(
                            color: _memberCount == 0
                                ? Colors.white24
                                : Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BatchStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _BatchStat({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: color.withValues(alpha: .6),
            fontSize: 8,
            letterSpacing: 1.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: GoogleFonts.orbitron(
            color: color,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  EMPTY BATCH STATE
// ─────────────────────────────────────────────────────────────────────────────

class _EmptyBatchState extends StatelessWidget {
  final VoidCallback onCreateTap;
  const _EmptyBatchState({required this.onCreateTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _amber.withValues(alpha: .1)),
        boxShadow: [
          BoxShadow(color: _amber.withValues(alpha: .04), blurRadius: 12),
        ],
      ),
      child: Column(
        children: [
          const Icon(Icons.folder_off_rounded, color: Colors.white12, size: 56),
          const SizedBox(height: 16),
          Text(
            'No Batches Created',
            style: GoogleFonts.orbitron(
              color: Colors.white38,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Create a batch to group students and enable\nbulk actions like LOCK ALL.',
            style: TextStyle(color: Colors.white24, fontSize: 11, height: 1.5),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: onCreateTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: _amber.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _amber.withValues(alpha: .3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.add_rounded, color: _amber, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    'Create First Batch',
                    style: GoogleFonts.orbitron(
                      color: _amber,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  LIVE STAT CARD
// ─────────────────────────────────────────────────────────────────────────────

class _LiveStatCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final Future<int> future;
  final String Function(int) formatter;

  const _LiveStatCard({
    required this.label,
    required this.icon,
    required this.color,
    required this.future,
    required this.formatter,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<int>(
      future: future,
      builder: (_, snap) {
        final value = snap.data ?? 0;
        final display = snap.connectionState == ConnectionState.done
            ? formatter(value)
            : '—';
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.withValues(alpha: .2)),
            boxShadow: [
              BoxShadow(color: color.withValues(alpha: .08), blurRadius: 16),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: color, size: 12),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: color.withValues(alpha: .7),
                        fontSize: 8,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                display,
                style: GoogleFonts.orbitron(
                  color: color,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  ACTION CARD
// ─────────────────────────────────────────────────────────────────────────────

class _ActionCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ActionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  State<_ActionCard> createState() => _ActionCardState();
}

class _ActionCardState extends State<_ActionCard> {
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
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _pressed ? widget.color.withValues(alpha: .1) : _card,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: _pressed
                ? widget.color.withValues(alpha: .5)
                : widget.color.withValues(alpha: .12),
          ),
          boxShadow: _pressed
              ? [
                  BoxShadow(
                    color: widget.color.withValues(alpha: .15),
                    blurRadius: 16,
                  ),
                ]
              : [],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: widget.color.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: widget.color.withValues(alpha: .2)),
              ),
              child: Icon(widget.icon, color: widget.color, size: 22),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.subtitle,
                    style: const TextStyle(color: Colors.white38, fontSize: 11),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: widget.color.withValues(alpha: .4),
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveStreamStatCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final Stream<int> stream;
  final String Function(int) formatter;
  final VoidCallback? onTap;

  const _LiveStreamStatCard({
    required this.label,
    required this.icon,
    required this.color,
    required this.stream,
    required this.formatter,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<int>(
      stream: stream,
      builder: (_, snap) {
        final value = snap.data ?? 0;
        final display = snap.hasData ? formatter(value) : '—';
        return GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: color.withValues(alpha: .2)),
              boxShadow: [
                BoxShadow(color: color.withValues(alpha: .08), blurRadius: 16),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: color, size: 12),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: color.withValues(alpha: .7),
                          fontSize: 8,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  display,
                  style: GoogleFonts.orbitron(
                    color: color,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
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
