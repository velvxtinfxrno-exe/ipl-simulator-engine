/// V3.3 rules: every tunable number in one place.
///
/// Values marked [rulebook] come straight from the V3.3 document. The rest are
/// [chosen]: the rulebook describes the rule but gives no number.
library;

import 'player.dart';

class V33 {
  // ---- Positions -------------------------------------------------------
  /// [rulebook] Batting out of position costs 20% of skill.
  static const double wrongSpotFactor = 0.80;

  // ---- Psychology (per ball) --------------------------------------------
  /// [rulebook] A new batter's chance of edging is doubled for 4 deliveries.
  static const int vulnerableBalls = 4;
  static const double vulnerableEdge = 2.0;
  /// [chosen, owner-approved] Only edges double: about 40% of T20 dismissals are
  /// edges, so the overall wicket chance rises 1.4x rather than 2x.
  static const double edgeShare = 0.40;
  static const double vulnerableWicket = 1 + edgeShare * (vulnerableEdge - 1);

  /// [rulebook] After 30 balls a batter is in "Flow State".
  static const int flowBalls = 30;
  /// [chosen] "Nearly unstoppable": +15% skill and 30% less likely to get out.
  static const double flowSkill = 1.15;
  static const double flowWicket = 0.70;

  /// [chosen] Nervous 90s: a batter on 90-99 is 30% more likely to get out.
  static const double nervousWicket = 1.30;

  /// [rulebook] Survival Veto: 3 wickets in the Powerplay. Page 8 says it only
  /// works with an Anchor at the crease; without one the side can collapse.
  static const int vetoWickets = 3;
  /// [chosen] It lasts 30 legal balls and the batters stop swinging.
  static const int vetoBalls = 30;
  static const double vetoSix = 0.30, vetoFour = 0.70, vetoDot = 1.20, vetoWicket = 0.60;

  /// [chosen] Structural collapse: 3 wickets in 18 balls with no Anchor in.
  static const int collapseWickets = 3, collapseWindow = 18;
  static const double collapseWicket = 1.30;

  /// [chosen] Scoreboard pressure in a chase when more than 10 an over is needed:
  /// more big shots, and 5% more wickets for each run above 10 (at most +50%).
  static const double pressureRate = 10.0;
  static const double pressureFour = 1.10, pressureSix = 1.25;
  static const double pressureWicketPerRun = 0.05, pressureWicketMax = 1.50;

  // ---- Chemistry (whole innings) ----------------------------------------
  /// [rulebook] 3 or more Anchors slow the team down.
  static const int anchorOverload = 3;
  /// [chosen] Boundaries 15% rarer, dots 10% more common.
  static const double anchorBoundary = 0.85, anchorDot = 1.10;

  /// [chosen] Left/right mix in the top 5: boundaries 5% more common.
  static const double leftRightBoundary = 1.05;

  /// [rulebook] 4 different bowler types; [chosen] 8% more wickets.
  static const int diversityTypes = 4;
  static const double diversityWicket = 1.08;

  /// [rulebook] 3+ bowlers who bowl the same way (same style and DNA); [chosen] 8% fewer wickets.
  static const int copycatCount = 3;
  static const double copycatWicket = 0.92;

  /// [chosen] A "star" bowler has a bowling score of 90+; without one, 8% fewer wickets.
  static const int starBowlerScore = 90;
  static const double noStarWicket = 0.92;

  /// [chosen] Deep Guard: the #8 batter has a batting score of 60+.
  static const int deepGuardScore = 60;

  // ---- TSR points (pre-match scanner) -----------------------------------
  /// [chosen] Batting power of a good top 7 adds up to about 7 points and a full
  /// bowling plan to about 7 points, so bonuses are sized against those.
  static const double tsrLeftRight = 0.50, tsrDeepGuard = 0.30, tsrDiversity = 0.50;
  static const double tsrAnchorOverload = -0.70, tsrCopycat = -0.40, tsrNoStar = -0.50;

  // ---- Regression (between matches) -------------------------------------
  /// [rulebook] Three 50s in a row: 15% chance of a first-ball duck next game.
  static const int hotStreak = 3;
  static const double goldenDuckChance = 0.15;
  /// [rulebook] 65+ average cap; [chosen] over the last 5 innings, -10% skill next game.
  static const int averageWindow = 5;
  static const double averageCap = 65, averageCapFactor = 0.90;
  /// [rulebook] 1-in-8 disaster day for the best players (tier 1); [chosen] -25% skill.
  static const int disasterOdds = 8;
  static const double disasterFactor = 0.75;
  /// [rulebook] Dominating one opponent for two games; [chosen] 50+ both times, -15% in the third.
  static const double dominanceFactor = 0.85;
}

/// Everything that adjusts one delivery. Factors multiply; 1.0 means no change.
class BallContext {
  BallContext({
    this.batFactor = 1,
    this.bowlFactor = 1,
    this.dotFactor = 1,
    this.fourFactor = 1,
    this.sixFactor = 1,
    this.wicketFactor = 1,
    this.forcedWicketChance = 0,
    Set<String>? tags,
  }) : tags = tags ?? {};

  double batFactor, bowlFactor, dotFactor, fourFactor, sixFactor, wicketFactor;

  /// Chance the ball is a wicket regardless of skill (golden duck rule).
  double forcedWicketChance;

  /// Which rules fired, for commentary and match reports.
  final Set<String> tags;

  static final BallContext none = BallContext();

  void boundaries(double f) {
    fourFactor *= f;
    sixFactor *= f;
  }
}

/// Team structure checks from the rulebook's chemistry section.
class Chemistry {
  Chemistry._(this.anchors, this.leftRightMix, this.deepGuard);

  /// Batting-side checks on an XI in batting order.
  factory Chemistry.batting(List<Cricketer> order) {
    final anchors = order.where((p) => p.batting?.dna == 'ANCHOR').length;
    final hands = order.take(5).map((p) => p.batting?.hand).whereType<String>().toSet();
    final no8 = order.length > 7 ? order[7].batting?.score ?? 0 : 0;
    return Chemistry._(anchors, hands.length > 1, no8 >= V33.deepGuardScore);
  }

  final int anchors;
  final bool leftRightMix;
  final bool deepGuard;

  bool get anchorOverload => anchors >= V33.anchorOverload;

  void applyTo(BallContext c) {
    if (anchorOverload) {
      c.boundaries(V33.anchorBoundary);
      c.dotFactor *= V33.anchorDot;
      c.tags.add('anchor_overload');
    }
    if (leftRightMix) c.boundaries(V33.leftRightBoundary);
  }
}

/// Bowling-side checks on the bowlers who actually bowl.
class AttackChemistry {
  AttackChemistry._(this.types, this.copycat, this.hasStar);

  factory AttackChemistry.of(Iterable<Cricketer> bowlers) {
    final list = bowlers.toSet().where((p) => p.bowling != null).toList();
    final types = list.map((p) => p.bowling!.dna).toSet().length;
    final ways = <String, int>{};
    for (final p in list) {
      final key = '${p.bowling!.style}/${p.bowling!.dna}';
      ways[key] = (ways[key] ?? 0) + 1;
    }
    final copycat = ways.values.any((n) => n >= V33.copycatCount);
    final star = list.any((p) => p.bowling!.score >= V33.starBowlerScore);
    return AttackChemistry._(types, copycat, star);
  }

  final int types;
  final bool copycat;
  final bool hasStar;

  bool get diverse => types >= V33.diversityTypes;

  void applyTo(BallContext c) {
    if (diverse) c.wicketFactor *= V33.diversityWicket;
    if (copycat) c.wicketFactor *= V33.copycatWicket;
    if (!hasStar) c.wicketFactor *= V33.noStarWicket;
  }
}
