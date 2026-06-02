import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:quest_lift/widgets/base_scaffold.dart';

class LevelUpScreen extends StatelessWidget {
  const LevelUpScreen({super.key});

  // Theme Colors based on your image
  static const bgColor = Color(0xFF09090C);
  static const surfaceColor = Color(0xFF13131A);
  static const cardColor = Color(0xFF181820);
  static const neonYellow = Color(0xFFFFD700);
  static const neonPurple = Color(0xFFA855F7);
  static const brightPurple = Color(0xFF9D4EDD); // Button color
  static const neonCyan = Color(0xFF2DD4BF);

  @override
  Widget build(BuildContext context) {
    return BaseScaffold(
      backgroundColor: Colors.black,
      showAiFab: false,
      body: Stack(
        children: [
          // 1. Background Grid & Particles
          Positioned.fill(child: CustomPaint(painter: _GridPainter())),
          _buildParticles(),

          // 2. Main Content
          SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 40),

                // HEADER: LEVEL UP!
                Text(
                  "LEVEL UP!",
                  style: GoogleFonts.lexendMega(
                    fontSize: 42,
                    fontWeight: FontWeight.w900,
                    color: neonYellow,
                    letterSpacing: 2,
                    shadows: [
                      Shadow(
                        color: neonYellow.withValues(alpha: 0.5),
                        blurRadius: 20,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // STATUS EVOLVED Divider
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 60),
                  child: Row(
                    children: [
                      Expanded(
                        child: Divider(
                          color: neonPurple.withValues(alpha: 0.5),
                          thickness: 2,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          "STATUS EVOLVED",
                          style: GoogleFonts.orbitron(
                            color: neonPurple,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 3,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Divider(
                          color: neonPurple.withValues(alpha: 0.5),
                          thickness: 2,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 50),

                // 3. Glowing Center Badge
                _buildCenterBadge(),

                const Spacer(),

                // 4. Bottom Sheet Card (Unlocks)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: surfaceColor,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.05),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.5),
                        blurRadius: 20,
                        offset: const Offset(0, -5),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Title
                      Row(
                        children: [
                          const Icon(
                            LucideIcons.sparkles,
                            color: neonYellow,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            "New Unlocks",
                            style: GoogleFonts.inter(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // List Items
                      _buildUnlockItem(
                        icon: LucideIcons.medal,
                        iconBgColor: neonPurple.withValues(alpha: 0.15),
                        iconColor: neonPurple,
                        title: "Urban Stalker",
                        subtitle: "New Player Title",
                        subtitleColor: neonPurple.withValues(alpha: 0.8),
                        trailing: _buildYellowCheckBadge(),
                      ),
                      const SizedBox(height: 12),

                      _buildUnlockItem(
                        icon: LucideIcons.zap,
                        iconBgColor: neonCyan.withValues(alpha: 0.15),
                        iconColor: neonCyan,
                        title: "Daily Multiplier",
                        subtitle: "2.5x XP Active",
                        subtitleColor: neonCyan.withValues(alpha: 0.8),
                        trailing: Icon(
                          LucideIcons.lock,
                          color: Colors.white.withValues(alpha: 0.2),
                          size: 18,
                        ),
                      ),
                      const SizedBox(height: 12),

                      _buildUnlockItem(
                        icon: LucideIcons.map,
                        iconBgColor: Colors.white.withValues(alpha: 0.05),
                        iconColor: neonCyan.withValues(alpha: 0.6),
                        title: "Neon Map Skin",
                        subtitle: "Visual Customization",
                        subtitleColor: Colors.white.withValues(alpha: 0.4),
                        trailing: Icon(
                          LucideIcons.palette,
                          color: Colors.white.withValues(alpha: 0.2),
                          size: 18,
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Continue Button
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: brightPurple,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            elevation: 8,
                            shadowColor: brightPurple.withValues(alpha: 0.5),
                          ),
                          onPressed: () {
                            Navigator.pop(context); // Go back to profile
                          },
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                "CONTINUE",
                                style: GoogleFonts.inter(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.5,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(
                                LucideIcons.arrowRight,
                                color: Colors.white,
                                size: 20,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // 5. Footer Tech Text
                Text(
                  "QUESTLIFT V2.4.0 // SECTOR 7 CONNECTION STABLE",
                  style: GoogleFonts.robotoMono(
                    color: Colors.white.withValues(alpha: 0.3),
                    fontSize: 9,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- COMPONENT HELPERS ---

  Widget _buildCenterBadge() {
    return SizedBox(
      width: 220,
      height: 220,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Background Cyan Offset Diamond
          Transform.rotate(
            angle: pi / 4,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                border: Border.all(
                  color: neonCyan.withValues(alpha: 0.4),
                  width: 1.5,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
            ),
          ),

          // Foreground Glowing Purple Diamond
          Transform.rotate(
            angle: pi / 4,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                border: Border.all(color: neonPurple, width: 2),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  // FIXED: Removed the invalid 'inset: true' parameter
                  BoxShadow(
                    color: neonPurple.withValues(alpha: 0.3),
                    blurRadius: 40,
                    spreadRadius: 5,
                  ),
                  BoxShadow(
                    color: neonPurple.withValues(alpha: 0.2),
                    blurRadius: 80,
                    spreadRadius: -10,
                  ),
                ],
              ),
            ),
          ),

          // Center Text
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "6",
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 64,
                  fontWeight: FontWeight.bold,
                  height: 1.1,
                ),
              ),
              Text(
                "TIER: ELITE",
                style: GoogleFonts.orbitron(
                  color: neonCyan,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUnlockItem({
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required String title,
    required String subtitle,
    required Color subtitleColor,
    required Widget trailing,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: iconBgColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.inter(
                    color: subtitleColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }

  Widget _buildYellowCheckBadge() {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: neonYellow,
        shape: BoxShape.rectangle,
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Icon(
        Icons.check,
        color: Colors.black,
        size: 16,
        weight: 700,
      ),
    );
  }

  Widget _buildParticles() {
    return Stack(
      children: [
        // Top Left Purple Diamond
        Positioned(
          top: 100,
          left: 50,
          child: Transform.rotate(
            angle: pi / 4,
            child: Container(width: 10, height: 10, color: neonPurple),
          ),
        ),
        // Top Cyan Diamond
        Positioned(
          top: 40,
          right: 150,
          child: Transform.rotate(
            angle: pi / 4,
            child: Container(width: 8, height: 8, color: neonCyan),
          ),
        ),
        // Right Yellow Circle
        Positioned(
          top: 300,
          right: 30,
          child: Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: neonYellow,
              shape: BoxShape.circle,
            ),
          ),
        ),
        // Right Cyan Circle
        Positioned(
          top: 180,
          right: 60,
          child: Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: neonCyan,
              shape: BoxShape.circle,
            ),
          ),
        ),
        // Bottom Left Yellow Star/Dot
        Positioned(
          bottom: 400,
          left: 40,
          child: Container(
            width: 5,
            height: 5,
            decoration: const BoxDecoration(
              color: neonYellow,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ],
    );
  }
}

// Custom Grid Background Painter
class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.03)
      ..strokeWidth = 1;

    // Draw vertical lines
    for (double i = 0; i < size.width; i += 30) {
      canvas.drawLine(Offset(i, 0), Offset(i, size.height), paint);
    }
    // Draw horizontal lines
    for (double j = 0; j < size.height; j += 30) {
      canvas.drawLine(Offset(0, j), Offset(size.width, j), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
