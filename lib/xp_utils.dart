// ─── Dynamic Leveling System ─────────────────────────────────────────────────
//
// Formula: Level 1 → 500 XP, Level 2 → 750 XP, Level 3 → 1125 XP …
//          i.e. xpRequired(level) = 500 × 1.5^(level-1)
//
// Usage:
//   final level  = XpUtils.currentLevel(userXp);
//   final target = XpUtils.xpForLevel(level + 1);   // XP needed for next level
//   final base   = XpUtils.xpForLevel(level);        // XP at start of this level

import 'dart:math' as math;

class XpUtils {
  static const double _base = 500;
  static const double _multiplier = 1.5;

  /// Total cumulative XP required to *reach* [level].
  static int xpRequiredToReach(int level) {
    if (level <= 1) return 0;
    double total = 0;
    for (int l = 1; l < level; l++) {
      total += _base * math.pow(_multiplier, l - 1);
    }
    return total.round();
  }

  /// XP needed to complete [level] and advance to the next one.
  static int xpForLevel(int level) {
    return (_base * math.pow(_multiplier, level - 1)).round();
  }

  /// The level a player is at given [totalXp] earned.
  static int currentLevel(int totalXp) {
    int level = 1;
    int cumulative = 0;
    while (true) {
      final needed = xpForLevel(level);
      if (cumulative + needed > totalXp) break;
      cumulative += needed;
      level++;
    }
    return level;
  }

  /// XP earned within the current level (for the progress bar numerator).
  static int xpInCurrentLevel(int totalXp) {
    final level = currentLevel(totalXp);
    return totalXp - xpRequiredToReach(level);
  }

  /// XP needed to complete the current level (progress bar denominator).
  static int xpNeededForCurrentLevel(int totalXp) {
    return xpForLevel(currentLevel(totalXp));
  }

  /// Progress fraction [0.0 – 1.0] within the current level.
  static double levelProgress(int totalXp) {
    final earned = xpInCurrentLevel(totalXp);
    final needed = xpNeededForCurrentLevel(totalXp);
    if (needed <= 0) return 1.0;
    return (earned / needed).clamp(0.0, 1.0);
  }

  /// Returns the League Name for a given level
  static String getLeagueName(int level) {
    if (level < 5) return 'BRONZE LEAGUE';
    if (level < 10) return 'SILVER LEAGUE';
    if (level < 20) return 'GOLD LEAGUE';
    return 'PLATINUM LEAGUE';
  }

  /// Returns the tier up message if applicable, else null
  static String? checkTierUp(int oldXp, int newXp) {
    final oldLevel = currentLevel(oldXp);
    final newLevel = currentLevel(newXp);
    final oldLeague = getLeagueName(oldLevel);
    final newLeague = getLeagueName(newLevel);

    if (oldLeague != newLeague) {
      return 'RANK UP! You have advanced to $newLeague!';
    }
    return null;
  }
}
