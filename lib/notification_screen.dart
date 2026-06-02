import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:quest_lift/widgets/base_scaffold.dart';
import 'package:quest_lift/widgets/shimmer_skeleton.dart';

class NotificationScreen extends StatelessWidget {
  const NotificationScreen({super.key});

  static const bg = Color(0xFF0B0616);
  static const cardBg = Color(0xFF1A1230);
  static const accent = Color(0xFF8B5CF6);

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return BaseScaffold(
      showAiFab: false,
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'NOTIFICATION CENTER',
          style: GoogleFonts.orbitron(
            fontSize: 18,
            color: Colors.white,
            letterSpacing: 1.5,
          ),
        ),
      ),
      body: user == null
          ? const Center(child: Text("ACCESS DENIED"))
          : StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .doc(user.uid)
                  .collection('quests')
                  .where('status', whereIn: ['active', 'FAILED'])
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: 5,
                    itemBuilder: (_, __) => const SecurityProtocolSkeleton(),
                  );
                }

                if (snapshot.hasError) {
                  return const Center(
                    child: Text(
                      "Data Error. Cannot retrieve comms.",
                      style: TextStyle(color: Colors.red),
                    ),
                  );
                }

                var docs = snapshot.data?.docs ?? [];
                // Sort to show newest deadline or newest added first
                docs.sort((a, b) {
                  final aData = a.data() as Map<String, dynamic>;
                  final bData = b.data() as Map<String, dynamic>;
                  final aTime = aData['createdAt'] as Timestamp?;
                  final bTime = bData['createdAt'] as Timestamp?;
                  if (aTime == null && bTime == null) return 0;
                  if (aTime == null) return 1;
                  if (bTime == null) return -1;
                  return bTime.compareTo(aTime);
                });

                if (docs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          LucideIcons.bellRing,
                          color: Colors.white24,
                          size: 64,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          "SYSTEM QUIET",
                          style: GoogleFonts.orbitron(
                            color: Colors.white54,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          "No pending tasks detected.",
                          style: TextStyle(color: Colors.white38),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final quest = docs[index].data() as Map<String, dynamic>;
                    final isGlobal = quest['isGlobal'] == true;
                    final isFailed = quest['status'] == 'FAILED';

                    // Compute deadline text
                    String deadlineText = "No deadline set";
                    if (quest['deadline'] != null) {
                      final dl = (quest['deadline'] as Timestamp).toDate();
                      deadlineText =
                          "${dl.day}/${dl.month}/${dl.year} ${dl.hour.toString().padLeft(2, '0')}:${dl.minute.toString().padLeft(2, '0')}";
                    }

                    final Color primaryColor = isFailed
                        ? const Color(0xFFEF4444)
                        : (isGlobal ? const Color(0xFFEF4444) : accent);

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: primaryColor.withValues(alpha: 0.3),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: primaryColor.withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isFailed
                                  ? Icons.report_problem
                                  : (isGlobal
                                      ? Icons.assignment_late
                                      : LucideIcons.bellRing),
                              color: primaryColor,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isFailed
                                      ? "FAILED / EXPIRED MISSION"
                                      : (isGlobal
                                          ? "MANDATORY MISSION ALERT"
                                          : "PENDING MISSION ALERT"),
                                  style: GoogleFonts.orbitron(
                                    color: primaryColor,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  quest['title'] ?? 'Unknown',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  isFailed
                                      ? "Deadline was: $deadlineText"
                                      : "Deadline: $deadlineText",
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
