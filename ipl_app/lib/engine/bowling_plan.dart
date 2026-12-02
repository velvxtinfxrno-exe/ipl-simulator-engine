/// V3.3 "Total Bowling Control": the manager names the bowler for every over,
/// separately for each of the four pitches, and the engine follows it exactly.
library;

import 'environment.dart';

const int t20Overs = 20;
const int t20Quota = 4;

enum Phase {
  powerplay('Powerplay', 0, 6),
  middle('Middle', 6, 15),
  death('Death', 15, 20);

  const Phase(this.label, this.start, this.end);
  final String label;
  final int start; // first over, 0-based
  final int end; // one past the last over

  static Phase ofOver(int over) => values.firstWhere((p) => over >= p.start && over < p.end);
}

class InvalidBowlingPlan implements Exception {
  InvalidBowlingPlan(this.message);
  final String message;
  @override
  String toString() => message;
}

/// For each pitch, the id of the bowler for each of the 20 overs.
class BowlingPlan {
  BowlingPlan(Map<Pitch, List<String>> overs)
      : overs = {for (final e in overs.entries) e.key: List.unmodifiable(e.value)};

  final Map<Pitch, List<String>> overs;

  List<String>? forPitch(Pitch pitch) => overs[pitch];

  /// Checks every pitch's plan: 20 overs, bowlers from [squadIds], at most 4 overs
  /// each, and nobody bowling two overs in a row. All four pitches must be planned.
  void validate(Set<String> squadIds) {
    for (final pitch in Pitch.values) {
      final plan = overs[pitch];
      if (plan == null) throw InvalidBowlingPlan('No bowling plan for the ${pitch.label} pitch.');
      if (plan.length != t20Overs) {
        throw InvalidBowlingPlan('${pitch.label} plan has ${plan.length} overs; it needs $t20Overs.');
      }
      final count = <String, int>{};
      for (var i = 0; i < plan.length; i++) {
        final id = plan[i];
        if (!squadIds.contains(id)) {
          throw InvalidBowlingPlan('${pitch.label} over ${i + 1}: $id is not in the playing XI.');
        }
        if (i > 0 && plan[i - 1] == id) {
          throw InvalidBowlingPlan('${pitch.label} over ${i + 1}: $id cannot bowl two overs in a row.');
        }
        count[id] = (count[id] ?? 0) + 1;
        if (count[id]! > t20Quota) {
          throw InvalidBowlingPlan('${pitch.label}: $id is given more than $t20Quota overs.');
        }
      }
    }
  }

  /// Overs per bowler in [phase] on [pitch], e.g. {'bumrah': 2}.
  Map<String, int> phaseCounts(Pitch pitch, Phase phase) {
    final result = <String, int>{};
    for (final id in overs[pitch]!.sublist(phase.start, phase.end)) {
      result[id] = (result[id] ?? 0) + 1;
    }
    return result;
  }

  /// The same 20-over plan on every pitch.
  factory BowlingPlan.same(List<String> twentyOvers) =>
      BowlingPlan({for (final p in Pitch.values) p: twentyOvers});
}
