import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:quest_lift/screens/chat_master_screen.dart';
import 'package:quest_lift/services/ai_service.dart';
import 'package:quest_lift/services/drive_service.dart';

/// ── Nexus History Screen ───────────────────────────────────────────────────
/// Lists all past AI Architect sessions and lets the user tap to resume them.
/// Each session is stored as a document in users/{uid}/chat_sessions with a
/// sub-collection "messages".
class ChatHistoryScreen extends StatelessWidget {
  const ChatHistoryScreen({super.key});

  static const _accent = Color(0xFF8B5CF6);
  static const _pink = Color(0xFFD946EF);
  static const _bg = Color(0xFF08080C);

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: const Color(0xFF130020),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white70),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            const Icon(Icons.history_edu, color: _pink, size: 20),
            const SizedBox(width: 10),
            Text(
              "NEXUS ARCHIVES",
              style: GoogleFonts.orbitron(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
                fontSize: 14,
              ),
            ),
          ],
        ),
        actions: [
          _CloudSyncButton(accent: _accent),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [_accent.withValues(alpha: 0), _pink, _accent.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
      ),
      body: user == null
          ? const Center(
              child: Text(
                "Not logged in.",
                style: TextStyle(color: Colors.white38),
              ),
            )
          : StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .doc(user.uid)
                  .collection('chat_sessions')
                  .orderBy('updatedAt', descending: true)
                  .limit(50)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: _accent),
                  );
                }

                final docs = snapshot.data?.docs ?? [];
                if (docs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.auto_awesome,
                          color: _accent.withValues(alpha: 0.4),
                          size: 64,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          "NO ARCHIVED SESSIONS",
                          style: GoogleFonts.orbitron(
                            color: Colors.white24,
                            letterSpacing: 2,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "Start a conversation with the AI Architect\nto see your sessions here.",
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(color: Colors.white24, fontSize: 11),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final data = docs[index].data() as Map<String, dynamic>;
                    final sessionId = data['sessionId'] as String? ?? docs[index].id;
                    final title = data['title'] as String? ?? 'Untitled Session';
                    final updatedAt = data['updatedAt'] as Timestamp?;
                    final messageCount = (data['messageCount'] as num?)?.toInt() ?? 0;
                    final dateStr = updatedAt != null
                        ? _formatDate(updatedAt.toDate())
                        : 'Unknown date';

                    return _SessionCard(
                      title: title,
                      dateStr: dateStr,
                      messageCount: messageCount,
                      accent: _accent,
                      pink: _pink,
                      onTap: () {
                        // Navigate to ChatMasterScreen reusing the session
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ChatMasterScreen(
                              aiService: AIService(),
                              sessionId: sessionId,
                              sessionTitle: title,
                            ),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
    );
  }

  String _formatDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final hour = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return "${dt.day} ${months[dt.month - 1]} ${dt.year} • $hour:$min";
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _SessionCard extends StatelessWidget {
  final String title;
  final String dateStr;
  final int messageCount;
  final Color accent;
  final Color pink;
  final VoidCallback onTap;

  const _SessionCard({
    required this.title,
    required this.dateStr,
    required this.messageCount,
    required this.accent,
    required this.pink,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF120025),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: accent.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.chat_bubble_outline_rounded, color: pink, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.inter(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    dateStr,
                    style: GoogleFonts.inter(
                      color: Colors.white38,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    "$messageCount msgs",
                    style: GoogleFonts.orbitron(
                      color: accent,
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Icon(Icons.chevron_right, color: Colors.white24, size: 18),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _CloudSyncButton extends StatefulWidget {
  final Color accent;
  const _CloudSyncButton({required this.accent});

  @override
  State<_CloudSyncButton> createState() => _CloudSyncButtonState();
}

class _CloudSyncButtonState extends State<_CloudSyncButton> {
  bool _isSyncing = false;

  Future<void> _restoreFromCloud() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() => _isSyncing = true);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("📡 Fetching archives from Nexus Cloud..."),
        duration: Duration(seconds: 2),
      ),
    );

    try {
      final jsonStr = await DriveService().fetchChatBackup();
      if (jsonStr == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("No backup found on Google Drive.")),
          );
        }
        return;
      }

      final List<dynamic> history = jsonDecode(jsonStr);
      final batch = FirebaseFirestore.instance.batch();
      final ref = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('quests');

      int restoredCount = 0;
      for (var item in history) {
        if (item is Map<String, dynamic>) {
          batch.set(ref.doc(), {
            ...item,
            'restoredAt': FieldValue.serverTimestamp(),
          });
          restoredCount++;
        }
      }

      await batch.commit();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("✅ SUCCESS: $restoredCount missions recovered!"),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint("Restore Error: $e");
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("Restore Failed: $e")));
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: "Cloud Sync",
      icon: _isSyncing
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Icon(Icons.cloud_download_outlined, color: widget.accent),
      onPressed: _isSyncing ? null : _restoreFromCloud,
    );
  }
}
