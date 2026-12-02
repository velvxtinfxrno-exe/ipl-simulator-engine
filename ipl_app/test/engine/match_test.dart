import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ipl_app/engine/engine.dart';

import 'helpers.dart';

/// An engine that bowls a fixed sequence of outcomes, for exact rule checks.
class Scripted extends SimulationCore {
  Scripted(this.script);
  final List<Outcome> script;
  int i = 0;
  @override
  BallResult bowl(Cricketer batter, Cricketer bowler, Pitch pitch, [BallContext? context]) =>
      BallResult(script[i++ % script.length], batter, bowler, context?.tags ?? const {});
}

Innings innings(List<Outcome> script, {int overs = 20, int? target}) =>
    Innings(teamA(), teamB(), MatchEnvironment(Pitch.neutral, overs), Scripted(script), target: target);

void main() {
  test('strike rotates on odd runs and at the end of the over', () {
    final inn = innings([Outcome.one, Outcome.dot, Outcome.dot, Outcome.dot, Outcome.dot, Outcome.dot]);
    inn.playBall();
    expect((inn.striker, inn.nonStriker), (1, 0));
    inn.playOver();
    expect((inn.striker, inn.nonStriker), (0, 1), reason: 'swapped again at the over end');
  });

  test('a wicket brings in the next batter', () {
    final inn = innings([Outcome.wicket]);
    inn.playBall();
    expect(inn.striker, 2);
    inn.playBall();
    expect(inn.striker, 3);
  });

  test('extras add a run but not a ball', () {
    final inn = innings([Outcome.wide, Outcome.noBall, Outcome.dot]);
    inn.playBall();
    inn.playBall();
    expect((inn.runs, inn.legalBalls), (2, 0));
    expect(inn.deliveries[1].label, '0.0');
    inn.playBall();
    expect(inn.deliveries.last.label, '0.1');
  });

  test('all out at the tenth wicket', () {
    final inn = innings([Outcome.wicket]);
    inn.playAll();
    expect((inn.wickets, inn.isComplete, inn.legalBalls), (10, true, 10));
    expect(() => inn.playBall(), throwsStateError);
  });

  test('innings ends after the last legal ball', () {
    final inn = innings([Outcome.dot], overs: 2);
    inn.playAll();
    expect(inn.legalBalls, 12);
    expect(inn.oversText, '2.0');
  });

  test('the target reached on an exact run ends the innings', () {
    final inn = innings([Outcome.four], target: 8);
    inn.playAll();
    expect((inn.runs, inn.legalBalls), (8, 2));
  });

  test('bowler quota', () {
    for (final (overs, quota) in [(1, 1), (5, 1), (6, 2), (10, 2), (20, 4), (50, 10)]) {
      expect(bowlerQuota(overs), quota, reason: '$overs overs');
    }
  });

  test('bowlers never bowl twice in a row and stay within quota', () {
    final inn = Innings(teamA(), teamB(), MatchEnvironment(Pitch.spin, 20), SimulationCore(Random(3)));
    final perOver = <String>[];
    while (!inn.isComplete) {
      final d = inn.playOver();
      perOver.add(d.first.result.bowler.id);
    }
    for (var i = 1; i < perOver.length; i++) {
      expect(perOver[i], isNot(perOver[i - 1]));
    }
    final counts = <String, int>{};
    for (final id in perOver) {
      counts[id] = (counts[id] ?? 0) + 1;
    }
    expect(counts.values.every((c) => c <= 4), isTrue);
  });

  test('playOver stops at the end of the over', () {
    final inn = Innings(teamA(), teamB(), MatchEnvironment(Pitch.neutral, 20), SimulationCore(Random(9)));
    final over = inn.playOver();
    expect(over.where((d) => d.result.isLegal), hasLength(6));
    expect(inn.legalBalls, 6);
  });

  test('a squad must have 11 different players', () {
    expect(() => Squad('Short', teamA().players.take(10).toList()), throwsA(isA<InvalidSquad>()));
    final p = teamA().players;
    expect(() => Squad('Dup', [...p.take(10), p.first]), throwsA(isA<InvalidSquad>()));
  });

  group('full matches', () {
    for (final pitch in Pitch.values) {
      test('invariants hold on a ${pitch.label} pitch', () {
        for (var seed = 0; seed < 25; seed++) {
          final m = CricketMatch(teamA(), teamB(), MatchEnvironment(pitch, 20), SimulationCore(Random(seed)));
          m.playAll();
          expect(m.isComplete, isTrue);
          expect(m.second!.target, m.first.runs + 1);
          for (final inn in [m.first, m.second!]) {
            expect(inn.legalBalls, lessThanOrEqualTo(120));
            expect(inn.wickets, lessThanOrEqualTo(10));
            expect(inn.runs, inn.deliveries.fold<int>(0, (s, d) => s + d.result.totalRuns));
            expect(inn.deliveries.last.runsAfter, inn.runs);
          }
          final r = m.result()!;
          expect(r == 'Match tied' || r.contains(' won by '), isTrue);
          final before = m.result();
          expect(() => m.playBall(), throwsStateError);
          expect(m.result(), before);
        }
      });
    }

    test('second innings chases the first total plus one', () {
      final m = CricketMatch(teamA(), teamB(), MatchEnvironment(Pitch.flat, 20), SimulationCore(Random(5)));
      m.playInnings();
      expect(m.second!.target, m.first.runs + 1);
      expect(m.second!.batting.name, 'Red');
    });

    // One-over matches with scripted balls: the first six go to Blue, the next to Red.
    CricketMatch oneOver(List<Outcome> script) =>
        CricketMatch(teamA(), teamB(), MatchEnvironment(Pitch.flat, 1), Scripted(script));
    const six4s = [Outcome.four, Outcome.four, Outcome.four, Outcome.four, Outcome.four, Outcome.four];
    const six0s = [Outcome.dot, Outcome.dot, Outcome.dot, Outcome.dot, Outcome.dot, Outcome.dot];

    test('result: defending side wins by runs', () {
      final m = oneOver([...six4s, ...six0s]);
      expect(m.result(), isNull);
      m.playAll();
      expect(m.result(), 'Blue won by 24 runs');
    });

    test('result: chasing side wins by wickets', () {
      final m = oneOver([...six0s, Outcome.wicket, Outcome.four]);
      m.playAll();
      expect(m.result(), 'Red won by 9 wickets');
    });

    test('result: tie', () {
      final m = oneOver([...six4s, ...six4s]);
      m.playAll();
      expect(m.result(), 'Match tied');
    });
  });

  test('T20 scores look like real cricket across many matches', () {
    final totals = <int>[];
    for (var seed = 0; seed < 200; seed++) {
      final m = CricketMatch(teamA(), teamB(), MatchEnvironment(Pitch.neutral, 20), SimulationCore(Random(seed)));
      m.playInnings();
      totals.add(m.first.runs);
    }
    final avg = totals.reduce((a, b) => a + b) / totals.length;
    expect(avg, inInclusiveRange(165, 215), reason: 'average first-innings total $avg');
  });

  test('plural', () {
    expect(plural(1, 'run'), '1 run');
    expect(plural(2, 'wicket'), '2 wickets');
    expect(plural(0, 'run'), '0 runs');
  });
}
