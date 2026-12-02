/// The ball-by-ball "power battle": batter rating vs bowler rating on the pitch.
///
/// Ported from the Cricket Simulation Engine (simulation.py).
library;

import 'dart:math';

import 'environment.dart';
import 'player.dart';
import 'rules.dart';

/// How strongly the batter-vs-bowler skill gap moves each outcome's weight,
/// in the order of [Outcome.values]. Positive grows when the batter is stronger.
const List<double> skillSensitivity = [-0.5, 0.3, 0.5, 0.5, 1.0, 1.2, -1.0, 0.0, 0.0];

/// Keeps every outcome possible and the total weight above zero.
const double minWeight = 0.1;

class BallResult {
  const BallResult(this.outcome, this.batter, this.bowler, [this.tags = const {}]);

  final Outcome outcome;
  final Cricketer batter;
  final Cricketer bowler;

  /// V3.3 rules that affected this ball (e.g. 'vulnerable', 'flow', 'veto').
  final Set<String> tags;

  int get runs => outcome.batRuns;
  int get extras => outcome.isExtra ? 1 : 0;
  int get totalRuns => runs + extras;
  bool get isWicket => outcome == Outcome.wicket;

  /// Wides and no-balls do not count as one of the over's six balls.
  bool get isLegal => !outcome.isExtra;
}

class SimulationCore {
  /// Pass a seeded [Random] to make results repeatable in tests.
  SimulationCore([Random? rng]) : rng = rng ?? Random();

  final Random rng;

  /// Pitch weights adjusted for the batter and the bowler.
  List<double> outcomeWeights(int batting, int bowling, Pitch pitch) {
    final skill = ((batting - bowling) / 100).clamp(-1.0, 1.0);
    final control = (100 - bowling) / 50; // weaker bowlers bowl more extras
    final base = pitch.weights;
    return [
      for (var i = 0; i < Outcome.values.length; i++)
        max(
          minWeight,
          Outcome.values[i].isExtra ? base[i] * control : base[i] * (1 + skillSensitivity[i] * skill),
        ),
    ];
  }

  BallResult bowl(Cricketer batter, Cricketer bowler, Pitch pitch, [BallContext? context]) {
    final c = context ?? BallContext.none;
    if (c.forcedWicketChance > 0 && rng.nextDouble() < c.forcedWicketChance) {
      return BallResult(Outcome.wicket, batter, bowler, c.tags);
    }
    final bat = (batter.battingOn(pitch) * c.batFactor).round().clamp(1, 100);
    final bowl = (bowler.bowlingOn(pitch) * c.bowlFactor).round().clamp(1, 100);
    final weights = outcomeWeights(bat, bowl, pitch);
    weights[Outcome.dot.index] *= c.dotFactor;
    weights[Outcome.four.index] *= c.fourFactor;
    weights[Outcome.six.index] *= c.sixFactor;
    weights[Outcome.wicket.index] *= c.wicketFactor;
    return BallResult(Outcome.values[pick(weights)], batter, bowler, c.tags);
  }

  /// Index chosen with probability proportional to its weight.
  int pick(List<double> weights) {
    final total = weights.fold<double>(0, (a, b) => a + b);
    var r = rng.nextDouble() * total;
    for (var i = 0; i < weights.length; i++) {
      r -= weights[i];
      if (r < 0) return i;
    }
    return weights.length - 1;
  }
}
