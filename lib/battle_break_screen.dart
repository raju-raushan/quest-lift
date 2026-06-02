import 'package:flutter/material.dart';
import 'package:quest_lift/widgets/base_scaffold.dart';

class BattleBreakScreen extends StatelessWidget {
  const BattleBreakScreen({super.key});

  static const Color bgDark = Color(0xFF0F001E);
  static const Color cardDark = Color(0xFF1B0033);
  static const Color accentPurple = Color(0xFFB026FF);
  static const Color accentBlue = Color(0xFF00E5FF);
  static const Color accentPink = Color(0xFFFF006E);

  @override
  Widget build(BuildContext context) {
    return BaseScaffold(
      backgroundColor: bgDark,
      showAiFab: false,
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 20),

            /// Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _backButton(context),
                  const Text(
                    "BATTLE_READY",
                    style: TextStyle(
                      color: accentPurple,
                      letterSpacing: 2,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 30),

            const Text(
              "CHOOSE YOUR COMBAT TACTIC",
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 30),

            /// Tactics List
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: const [
                  TacticCard(
                    title: "Neural Strike",
                    description:
                        "Engage in rapid-fire mental calculations to bypass firewalls.",
                    status: "LOCKED",
                    unlockText: "Unlock: Level 1",
                    color: accentPink,
                  ),
                  SizedBox(height: 20),
                  TacticCard(
                    title: "Memory Matrix",
                    description:
                        "Recall complex patterns to reinforce synaptic pathways.",
                    status: "ACTIVE",
                    unlockText: "Unlocked",
                    color: accentBlue,
                  ),
                  SizedBox(height: 20),
                  TacticCard(
                    title: "Code Breaker",
                    description:
                        "Decrypt sequence puzzles before the system reboots.",
                    status: "LOCKED",
                    unlockText: "Unlock: Level 5",
                    color: accentPurple,
                  ),
                  SizedBox(height: 20),
                  TacticCard(
                    title: "Quick Reflex",
                    description:
                        "Timed taps to deflect incoming malware fragments.",
                    status: "LOCKED",
                    unlockText: "Unlock: Level 3",
                    color: Colors.amber,
                  ),
                ],
              ),
            ),

            /// Bottom Section
            const SizedBox(height: 20),
            const Text(
              "Which tactic shall we use?",
              style: TextStyle(color: accentBlue, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 15),

            const CircleAvatar(
              radius: 40,
              backgroundImage: AssetImage("assets/fox.png"),
            ),

            const SizedBox(height: 10),

            const Text(
              "EXPLORER_FOX READY",
              style: TextStyle(color: accentPurple, letterSpacing: 2),
            ),

            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _backButton(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.pop(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24),
        ),
        child: const Text("← BACK", style: TextStyle(color: Colors.white)),
      ),
    );
  }
}

class TacticCard extends StatelessWidget {
  final String title;
  final String description;
  final String status;
  final String unlockText;
  final Color color;

  const TacticCard({
    super.key,
    required this.title,
    required this.description,
    required this.status,
    required this.unlockText,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1B0033),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(status, style: TextStyle(color: color)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(description, style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 10),
          Text(
            unlockText,
            style: TextStyle(color: status == "ACTIVE" ? Colors.green : color),
          ),
        ],
      ),
    );
  }
}
