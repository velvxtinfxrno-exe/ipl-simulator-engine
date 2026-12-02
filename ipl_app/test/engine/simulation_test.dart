import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ipl_app/engine/engine.dart';

import 'helpers.dart';

double share(SimulationCore e, int bat, int bowl, Pitch pitch, Outcome o) {
  final w = e.outcomeWeights(bat, bowl, pitch);
  return w[o.index] / w.reduce((a, b) => a + b);
}

void main() {
  final engine = SimulationCore(Random(1));

  test('a stronger batter scores more and gets out less', () {
    for (final pitch in Pitch.values) {
      expect(share(engine, 90, 50, pitch, Outcome.six), greaterThan(share(engine, 30, 50, pitch, Outcome.six)));
      expect(share(engine, 90, 50, pitch, Outcome.wicket), lessThan(share(engine, 30, 50, pitch, Outcome.wicket)));
    }
  });

  test('a weaker bowler bowls more extras', () {
    expect(share(engine, 50, 20, Pitch.neutral, Outcome.wide), greaterThan(share(engine, 50, 90, Pitch.neutral, Outcome.wide)));
  });

  test('extreme ratings never break the maths', () {
    for (final bat in [1, 100]) {
      for (final bowl in [1, 100]) {
        for (final pitch in Pitch.values) {
          final w = engine.outcomeWeights(bat, bowl, pitch);
          expect(w.every((x) => x >= minWeight && x.isFinite), isTrue);
        }
      }
    }
  });

  test('a seeded engine is repeatable', () {
    final a = SimulationCore(Random(42)), b = SimulationCore(Random(42));
    final bat = byName('Virat Kohli'), bowl = byName('Jasprit Bumrah');
    for (var i = 0; i < 200; i++) {
      expect(a.bowl(bat, bowl, Pitch.pace).outcome, b.bowl(bat, bowl, Pitch.pace).outcome);
    }
  });

  test('pick follows the weights', () {
    final e = SimulationCore(Random(7));
    final counts = List.filled(3, 0);
    for (var i = 0; i < 30000; i++) {
      counts[e.pick([1, 2, 7])]++;
    }
    expect(counts[0] / 30000, closeTo(0.1, 0.01));
    expect(counts[2] / 30000, closeTo(0.7, 0.015));
  });

  group('ball result', () {
    final bat = fake('a'), bowl = fake('b');
    for (final (o, runs, extras, legal, wicket) in [
      (Outcome.dot, 0, 0, true, false),
      (Outcome.four, 4, 0, true, false),
      (Outcome.six, 6, 0, true, false),
      (Outcome.wicket, 0, 0, true, true),
      (Outcome.wide, 0, 1, false, false),
      (Outcome.noBall, 0, 1, false, false),
    ]) {
      test(o.label, () {
        final r = BallResult(o, bat, bowl);
        expect([r.runs, r.extras, r.totalRuns, r.isLegal, r.isWicket], [runs, extras, runs + extras, legal, wicket]);
      });
    }
  });
}
