/// V3.3 Regression Engine ("the Fair-Play Umpire"): a player's recent form
/// changes how they start the next match.
library;

import 'dart:math';

import 'player.dart';
import 'rules.dart';

/// One past innings by a batter.
class InningsRecord {
  const InningsRecord({required this.opponent, required this.runs});
  final String opponent;
  final int runs;
}

/// How a player starts a match after the regression checks.
class FormModifier {
  const FormModifier({this.battingFactor = 1, this.goldenDuckChance = 0, this.reasons = const []});

  final double battingFactor;
  final double goldenDuckChance;
  final List<String> reasons;

  static const FormModifier normal = FormModifier();
}

/// Works out [player]'s modifier for a match against [opponent] from their
/// innings so far this season ([history], oldest first).
FormModifier formFor(Cricketer player, List<InningsRecord> history, String opponent, Random rng) {
  var factor = 1.0;
  var duck = 0.0;
  final reasons = <String>[];

  // Three 50s in a row: fatigue and opposition scouting.
  if (history.length >= V33.hotStreak &&
      history.sublist(history.length - V33.hotStreak).every((r) => r.runs >= 50)) {
    duck = V33.goldenDuckChance;
    reasons.add('golden_duck_risk');
  }

  // 65+ average cap over recent innings.
  if (history.length >= V33.averageWindow) {
    final recent = history.sublist(history.length - V33.averageWindow);
    final avg = recent.fold<int>(0, (s, r) => s + r.runs) / recent.length;
    if (avg >= V33.averageCap) {
      factor *= V33.averageCapFactor;
      reasons.add('average_cap');
    }
  }

  // Dominance hard-cap: two 50+ scores in a row against this opponent.
  final vsThem = history.where((r) => r.opponent == opponent).toList();
  if (vsThem.length >= 2 && vsThem.sublist(vsThem.length - 2).every((r) => r.runs >= 50)) {
    factor *= V33.dominanceFactor;
    reasons.add('dominance_cap');
  }

  // 1-in-8 disaster day for the best players.
  final tier1 = player.batting?.tier == 1 || player.bowling?.tier == 1;
  if (tier1 && rng.nextInt(V33.disasterOdds) == 0) {
    factor *= V33.disasterFactor;
    reasons.add('disaster_day');
  }

  return FormModifier(battingFactor: factor, goldenDuckChance: duck, reasons: reasons);
}
