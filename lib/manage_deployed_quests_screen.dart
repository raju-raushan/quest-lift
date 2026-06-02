import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'admin_geo_picker.dart';
import 'widgets/shimmer_skeleton.dart';

class ManageDeployedQuestsScreen extends StatefulWidget {
  final String orgName;
  const ManageDeployedQuestsScreen({super.key, required this.orgName});

  @override
  State<ManageDeployedQuestsScreen> createState() =>
      _ManageDeployedQuestsScreenState();
}

class _ManageDeployedQuestsScreenState
    extends State<ManageDeployedQuestsScreen> {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;
  static const _accent = Color(0xFF8B5CF6);
  static const _card = Color(0xFF1A1230);
  static const _bg = Color(0xFF0B0616);
  static const _danger = Color(0xFFFF4C6A);

  @override
  Widget build(BuildContext context) {
    final curUser = _auth.currentUser;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'MANAGE MISSIONS',
          style: GoogleFonts.orbitron(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: StreamBuilder<QuerySnapshot>(
          stream: _db
              .collectionGroup('quests')
              .where('orgName', isEqualTo: widget.orgName)
              .where('isGlobal', isEqualTo: true)
              .where('assignedBy', isEqualTo: curUser?.uid)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const DashboardSkeleton();
            }

            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline, color: _danger, size: 48),
                      const SizedBox(height: 16),
                      Text(
                        'DATABASE SYNC ERROR',
                        style: GoogleFonts.orbitron(
                          color: _danger,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        snapshot.error.toString(),
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            }

            // Group by title to show unique global missions
            final docs = snapshot.data?.docs ?? [];
            final Map<String, List<QueryDocumentSnapshot>> grouped = {};
            for (var doc in docs) {
              final title = (doc.data() as Map)['title'] ?? 'Untitled';
              grouped.putIfAbsent(title, () => []).add(doc);
            }

            if (grouped.isEmpty) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.rocket_launch_outlined,
                      color: Colors.white10,
                      size: 64,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'NO GLOBAL MISSIONS ACTIVE',
                      style: GoogleFonts.orbitron(
                        color: Colors.white24,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.all(20),
              itemCount: grouped.length,
              itemBuilder: (context, index) {
                final title = grouped.keys.elementAt(index);
                final missions = grouped[title]!;
                final data = missions.first.data() as Map<String, dynamic>;

                final completedCount = missions
                    .where((m) => (m.data() as Map)['status'] == 'completed')
                    .length;
                final totalCount = missions.length;

                String assignedDate = 'Unknown Date';
                if (data['createdAt'] is Timestamp) {
                  final dt = (data['createdAt'] as Timestamp).toDate();
                  assignedDate = '${dt.day}/${dt.month}/${dt.year}';
                }

                return Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: _card,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: _accent.withValues(alpha: 0.2)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: _accent.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.rocket_launch_rounded,
                              color: _accent,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.calendar_today_rounded,
                                      color: Colors.white38,
                                      size: 10,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      assignedDate,
                                      style: const TextStyle(
                                        color: Colors.white38,
                                        fontSize: 10,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Icon(
                                      Icons.people_alt_rounded,
                                      color: Colors.white38,
                                      size: 10,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '$completedCount/$totalCount Completed',
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.edit_outlined,
                              color: Colors.white38,
                              size: 20,
                            ),
                            onPressed: () =>
                                _editMission(title, data, missions),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              color: _danger,
                              size: 20,
                            ),
                            onPressed: () => _confirmDelete(title, missions),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        data['objective'] ?? '',
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 13,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    String title,
    List<QueryDocumentSnapshot> missions,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        title: Text(
          'TERMINATE MISSION',
          style: GoogleFonts.orbitron(color: Colors.white, fontSize: 14),
        ),
        content: Text(
          'This will delete "$title" from all ${missions.length} members. Continue?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('DELETE ALL'),
          ),
        ],
      ),
    );

    if (ok == true) {
      final batch = _db.batch();
      for (var doc in missions) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Mission Terminated Successfully')),
        );
      }
    }
  }

  Future<void> _editMission(
    String title,
    Map<String, dynamic> data,
    List<QueryDocumentSnapshot> missions,
  ) async {
    final titleCtrl = TextEditingController(text: title);
    final descCtrl = TextEditingController(text: data['objective'] ?? '');
    final xpCtrl = TextEditingController(text: (data['xp'] ?? 100).toString());

    // Geo state
    bool isGeoLinked = data['isGeoLinked'] == true;
    final latCtrl = TextEditingController(
      text: (data['geoLat'] ?? 22.7196).toString(),
    );
    final lngCtrl = TextEditingController(
      text: (data['geoLng'] ?? 75.8577).toString(),
    );
    final radiusCtrl = TextEditingController(
      text: (data['geoRadius'] ?? 50).toString(),
    );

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
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'EDIT GLOBAL MISSION',
                    style: GoogleFonts.orbitron(
                      color: _accent,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  _field(titleCtrl, 'Mission Title', Icons.title),
                  const SizedBox(height: 12),
                  _field(descCtrl, 'Objective', Icons.description),
                  const SizedBox(height: 12),
                  _field(
                    xpCtrl,
                    'XP Reward',
                    Icons.bolt,
                    keyboard: TextInputType.number,
                  ),
                  const SizedBox(height: 20),

                  SwitchListTile(
                    title: const Text(
                      'Location Linked',
                      style: TextStyle(color: Colors.white, fontSize: 13),
                    ),
                    value: isGeoLinked,
                    activeThumbColor: _accent,
                    onChanged: (v) => setModal(() => isGeoLinked = v),
                  ),

                  if (isGeoLinked)
                    AdminGeoSection(
                      latCtrl: latCtrl,
                      lngCtrl: lngCtrl,
                      radiusCtrl: radiusCtrl,
                    ),

                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: _accent),
                      onPressed: () async {
                        final batch = _db.batch();
                        final update = {
                          'title': titleCtrl.text.trim(),
                          'objective': descCtrl.text.trim(),
                          'xp': int.tryParse(xpCtrl.text) ?? 100,
                          'isGeoLinked': isGeoLinked,
                          if (isGeoLinked)
                            'geoLat': double.tryParse(latCtrl.text) ?? 22.7196,
                          if (isGeoLinked)
                            'geoLng': double.tryParse(lngCtrl.text) ?? 75.8577,
                          if (isGeoLinked)
                            'geoRadius': double.tryParse(radiusCtrl.text) ?? 50,
                        };
                        for (var doc in missions) {
                          batch.update(doc.reference, update);
                        }
                        await batch.commit();
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                        }
                      },
                      child: const Text('SYNC UPDATES'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _field(
    TextEditingController ctrl,
    String hint,
    IconData icon, {
    TextInputType? keyboard,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: keyboard,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        prefixIcon: Icon(icon, color: _accent.withValues(alpha: 0.5), size: 18),
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white24),
        filled: true,
        fillColor: _bg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}
