/// What a player is worth to the AI teams: a blend of the IPL_Predictor market
/// price and the player's strength in this game, scaled to the money in the room.
library;

import 'dart:math';

import '../engine/player.dart';

/// Playing role used for squad balance. (The rulebook marks no wicketkeepers,
/// so keepers count as batters.)
enum Role { batter, allRounder, pace, spin }

Role roleOf(Cricketer p) {
  final r = p.batting?.role;
  if (r == 'AR') return Role.allRounder;
  if (r == 'BAT' || r == 'WK' || r == 'WK-BAT') return Role.batter;
  if (p.bowling == null) return Role.batter;
  return p.bowling!.isPace ? Role.pace : Role.spin;
}

/// [chosen] Every squad need a player covers: an all-rounder who bowls spin
/// fills both the all-rounder and the spinner need. Bowlers need a bowling
/// score of 60+, batters a batting score of 60+.
Set<Role> rolesFilled(Cricketer p) {
  final bat = p.batting, bowl = p.bowling;
  return {
    roleOf(p),
    if (bat != null && bat.score >= 60 && bat.role != 'BOWL') Role.batter,
    if (bowl != null && bowl.score >= 60) bowl.isPace ? Role.pace : Role.spin,
  }..removeWhere((r) => r == Role.batter && bat?.role == 'AR' && bat!.score < 70);
}

/// Game strength 0-100+: best skill, plus a bonus for genuine all-rounders.
double strength(Cricketer p) {
  final bat = p.batting?.score ?? 0;
  final bowl = p.bowling?.score ?? 0;
  final best = max(bat, bowl).toDouble();
  final second = min(bat, bowl);
  return second >= 60 ? best + 0.3 * (second - 50) : best;
}

/// [chosen] Strength turned into lakh: steep at the top, like real auctions.
double ratingPrice(Cricketer p) {
  final s = strength(p);
  if (s <= 55) return 30;
  return 30 + 1500 * pow((s - 55) / 45, 2.5).toDouble();
}

class Valuation {
  /// [chosen] Half market (IPL_Predictor), half game strength.
  static const double mlWeight = 0.5;

  /// [chosen] AI teams plan to spend about 92% of all purses on the best players.
  static const double spendShare = 0.92;

  /// Value in lakh for every player, scaled so the best [slots] players add up to
  /// [spendShare] of the money in the room.
  static Map<String, double> forRoom(List<Cricketer> pool, {required int slots, required int totalPurseLakh}) {
    final raw = {
      for (final p in pool)
        p.id: mlWeight * (p.mlPriceCr ?? 0.3) * 100 + (1 - mlWeight) * ratingPrice(p),
    };
    final top = raw.values.toList()..sort((a, b) => b.compareTo(a));
    final topSum = top.take(slots).fold<double>(0, (s, v) => s + v);
    final scale = topSum == 0 ? 1.0 : spendShare * totalPurseLakh / topSum;
    return {for (final e in raw.entries) e.key: e.value * scale};
  }
}
