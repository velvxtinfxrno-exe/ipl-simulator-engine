import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ipl_app/engine/engine.dart';

import 'helpers.dart';

/// Bowls a fixed sequence and records the context each ball was given.
class Recording extends SimulationCore {
  Recording(this.script);
  final List<Outcome> script;
  final List<BallContext> seen = [];
  int i = 0;
  @override
  BallResult bowl(Cricketer batter, Cricketer bowler, Pitch pitch, [BallContext? context]) {
    seen.add(context!);
    return BallResult(script[i++ % script.length], batter, bowler, context.tags);
  }
}

const redFive = ['bhuvneshwar_kumar', 'josh_hazlewood', 'yash_dayal', 'krunal_pandya', 'suyash_sharma'];
List<String> rotate(List<String> five) => [for (var i = 0; i < 20; i++) five[i % 5]];

Squad redWithPlan(BowlingPlan plan) => Squad('Red', teamB().players, plan: plan);

Innings inn(List<Outcome> script, {Squad? batting, Squad? bowling, int? target, Map<String, FormModifier>? form}) =>
    Innings(batting ?? teamA(), bowling ?? teamB(), MatchEnvironment(Pitch.neutral, 20), Recording(script),
        target: target, form: form);

void main() {
  group('bowling plan', () {
    test('a valid plan is accepted and followed over by over', () {
      final overs = rotate(redFive);
      final red = redWithPlan(BowlingPlan.same(overs));
      final i = Innings(teamA(), red, MatchEnvironment(Pitch.neutral, 20), SimulationCore(Random(1)));
      expect(i.usesPlan, isTrue);
      final bowled = <String>[];
      while (!i.isComplete) {
        bowled.add(i.playOver().first.result.bowler.id);
      }
      expect(bowled, overs.take(bowled.length));
    });

    test('each pitch can have its own plan', () {
      final spinFirst = rotate(['suyash_sharma', 'krunal_pandya', 'bhuvneshwar_kumar', 'josh_hazlewood', 'yash_dayal']);
      final plan = BowlingPlan({
        for (final p in Pitch.values) p: p == Pitch.spin ? spinFirst : rotate(redFive),
      });
      final red = redWithPlan(plan);
      final onSpin = Innings(teamA(), red, MatchEnvironment(Pitch.spin, 20), SimulationCore(Random(2)));
      expect(onSpin.playOver().first.result.bowler.id, 'suyash_sharma');
      final onPace = Innings(teamA(), red, MatchEnvironment(Pitch.pace, 20), SimulationCore(Random(2)));
      expect(onPace.playOver().first.result.bowler.id, 'bhuvneshwar_kumar');
    });

    test('plans breaking the rules are rejected', () {
      final good = rotate(redFive);
      final cases = <String, List<String>>{
        'too short': good.sublist(0, 19),
        'not in XI': [...good.sublist(0, 19), 'jasprit_bumrah'],
        'two in a row': ['bhuvneshwar_kumar', 'bhuvneshwar_kumar', ...good.sublist(2)],
        'over quota': [for (var i = 0; i < 20; i++) i.isEven ? 'bhuvneshwar_kumar' : redFive[1 + i % 4]],
      };
      for (final e in cases.entries) {
        expect(() => redWithPlan(BowlingPlan.same(e.value)), throwsA(isA<InvalidBowlingPlan>()), reason: e.key);
      }
      expect(() => redWithPlan(BowlingPlan({Pitch.neutral: good})), throwsA(isA<InvalidBowlingPlan>()),
          reason: 'all four pitches must be planned');
    });

    test('phases split 6 / 9 / 5 overs', () {
      final plan = BowlingPlan.same(rotate(redFive));
      int total(Phase ph) => plan.phaseCounts(Pitch.flat, ph).values.reduce((a, b) => a + b);
      expect([total(Phase.powerplay), total(Phase.middle), total(Phase.death)], [6, 9, 5]);
      expect(Phase.ofOver(0), Phase.powerplay);
      expect(Phase.ofOver(14), Phase.middle);
      expect(Phase.ofOver(19), Phase.death);
    });
  });

  group('psychology', () {
    test('a new batter is vulnerable for 4 balls, then not', () {
      final i = inn([Outcome.dot]);
      for (var b = 0; b < 6; b++) {
        i.playBall();
      }
      final ctx = (i.engine as Recording).seen;
      // Over 1 is all faced by the opener (dots, strike swaps only at the end).
      expect([for (final c in ctx) c.tags.contains('vulnerable')], [true, true, true, true, false, false]);
      expect(ctx.first.wicketFactor, greaterThan(ctx[5].wicketFactor));
    });

    test('after 30 balls a batter is in flow', () {
      final i = inn([Outcome.dot]);
      i.scoreOf(i.batting.players[0]).balls = 30;
      final c = i.contextFor(0);
      expect(c.tags, contains('flow'));
      expect(c.batFactor, greaterThan(1.0));
    });

    test('a batter on 90-99 gets nervous', () {
      final i = inn([Outcome.dot]);
      final s = i.scoreOf(i.batting.players[0]);
      s.balls = 10;
      s.runs = 94;
      expect(i.contextFor(0).tags, contains('nervous_90s'));
      s.runs = 100;
      expect(i.contextFor(0).tags, isNot(contains('nervous_90s')));
    });

    test('batting out of position costs 20%', () {
      // Jasprit Bumrah bats 8-11; open with him.
      final order = [byName('Jasprit Bumrah'), ...teamA().players.where((p) => p.name != 'Jasprit Bumrah')];
      final i = inn([Outcome.dot], batting: Squad('Blue', order));
      final c = i.contextFor(0);
      expect(c.tags, contains('wrong_spot'));
      expect(c.batFactor, closeTo(V33.wrongSpotFactor, 1e-9));
    });

    test('3 powerplay wickets trigger the Survival Veto when an Anchor is in', () {
      // Red's order starts with Virat Kohli, an Anchor; three wickets fall around him.
      final i = Innings(teamB(), teamA(), MatchEnvironment(Pitch.neutral, 20),
          Recording([Outcome.one, Outcome.wicket, Outcome.wicket, Outcome.wicket, Outcome.dot]));
      for (var b = 0; b < 5; b++) {
        i.playBall();
      }
      expect(i.vetoActive, isTrue);
      final anchorIn = [i.striker, i.nonStriker].any((x) => i.batting.players[x].batting?.dna == 'ANCHOR');
      expect(anchorIn, isTrue);
      final c = i.contextFor(i.striker);
      expect(c.tags, contains('veto'));
      expect(c.sixFactor, lessThan(1.0));
    });

    test('without an Anchor, quick wickets bring collapse risk instead', () {
      final i = inn([Outcome.wicket, Outcome.wicket, Outcome.wicket, Outcome.dot]);
      for (var b = 0; b < 3; b++) {
        i.playBall();
      }
      final c = i.contextFor(i.striker);
      expect(c.tags, contains('collapse'));
      expect(c.tags, isNot(contains('veto')));
    });

    test('scoreboard pressure when the chase needs more than 10 an over', () {
      final easy = inn([Outcome.dot], target: 150).contextFor(0);
      expect(easy.tags, isNot(contains('pressure')));
      final hard = inn([Outcome.dot], target: 260).contextFor(0);
      expect(hard.tags, contains('pressure'));
      expect(hard.wicketFactor, greaterThan(easy.wicketFactor));
    });
  });

  group('chemistry', () {
    test('anchor overload with 3 or more Anchors', () {
      final anchors = allPlayers.where((p) => p.batting?.dna == 'ANCHOR').take(3).toList();
      final rest = allPlayers.where((p) => p.batting != null && p.batting!.dna != 'ANCHOR').take(8).toList();
      expect(Chemistry.batting([...anchors, ...rest]).anchorOverload, isTrue);
      expect(Chemistry.batting([...anchors.take(2), ...rest, rest.first]).anchorOverload, isFalse);
    });

    test('left/right mix in the top 5', () {
      expect(Chemistry.batting(teamA().players).leftRightMix, isTrue, reason: 'Ishan Kishan and Tilak Varma are left-handed');
      final rights = allPlayers.where((p) => p.batting?.hand == 'RHB').take(11).toList();
      expect(Chemistry.batting(rights).leftRightMix, isFalse);
    });

    test('attack diversity, copycats and the star bowler', () {
      final red = [for (final id in redFive) byName(teamB().players.firstWhere((p) => p.id == id).name)];
      final a = AttackChemistry.of(red);
      expect(a.hasStar, red.any((p) => p.bowling!.score >= 90));
      final sameWay = allPlayers
          .where((p) => p.bowling?.style == 'RIGHT_ARM_PACE' && p.bowling?.dna == 'ENFORCER_PACE')
          .take(3);
      expect(AttackChemistry.of(sameWay).copycat, isTrue);
      final weak = allPlayers.where((p) => p.bowling != null && p.bowling!.score < 70).take(5);
      expect(AttackChemistry.of(weak).hasStar, isFalse);
    });
  });

  group('TSR scanner', () {
    test('gives a score for each of the four pitches', () {
      final r = scanAll(teamA());
      expect(r.keys, Pitch.values);
      for (final t in r.values) {
        expect(t.total, closeTo(t.batting + t.bowling + t.adjustments.fold<double>(0, (s, a) => s + a.points), 1e-9));
      }
    });

    test('batting counts only the top 7, with the 20% wrong-spot penalty', () {
      final order = teamA().players;
      final (power, wrong) = battingPower(order, Pitch.flat);
      var expected = 0.0;
      for (var i = 0; i < 7; i++) {
        final b = order[i].batting!;
        expected += b.pitch[Pitch.flat]! * (b.positions.contains(i + 1) ? 1 : V33.wrongSpotFactor);
      }
      expect(power, closeTo(expected, 1e-9));
      final swapped = [order[9], ...order.sublist(1, 9), order[0], order[10]]; // Bumrah opens
      expect(battingPower(swapped, Pitch.flat).$2, contains('Jasprit Bumrah'));
    });

    test('bowling is power per over times overs from the plan', () {
      final red = redWithPlan(BowlingPlan.same(rotate(redFive)));
      final t = scan(red, Pitch.spin);
      final expected = redFive.map((id) => red.byId(id).bowling!.perOver[Pitch.spin]! * 4).reduce((a, b) => a + b);
      expect(t.bowling, closeTo(expected, 1e-9));
    });
  });

  group('regression', () {
    List<InningsRecord> scores(List<int> runs, [String vs = 'X']) =>
        [for (final r in runs) InningsRecord(opponent: vs, runs: r)];
    final kohli = byName('Virat Kohli');
    final nobody = fake('nobody'); // tier 2, so never a disaster day

    test('three 50s in a row gives a 15% golden-duck chance', () {
      expect(formFor(nobody, scores([55, 61, 70]), 'Y', Random(0)).goldenDuckChance, V33.goldenDuckChance);
      expect(formFor(nobody, scores([55, 12, 70]), 'Y', Random(0)).goldenDuckChance, 0);
    });

    test('65+ average over the last 5 innings costs 10%', () {
      expect(formFor(nobody, scores([70, 80, 60, 75, 66]), 'Y', Random(0)).reasons, contains('average_cap'));
      expect(formFor(nobody, scores([70, 80, 20, 75, 30]), 'Y', Random(0)).reasons, isNot(contains('average_cap')));
    });

    test('dominating the same opponent twice triggers the hard-cap', () {
      final f = formFor(nobody, scores([52, 77], 'Blue'), 'Blue', Random(0));
      expect(f.reasons, contains('dominance_cap'));
      expect(formFor(nobody, scores([52, 77], 'Blue'), 'Green', Random(0)).reasons, isNot(contains('dominance_cap')));
    });

    test('tier-1 players have a disaster day about 1 game in 8', () {
      final rng = Random(11);
      var days = 0;
      for (var i = 0; i < 8000; i++) {
        if (formFor(kohli, const [], 'Y', rng).reasons.contains('disaster_day')) days++;
      }
      expect(days / 8000, closeTo(1 / 8, 0.012));
      expect(formFor(nobody, const [], 'Y', Random(0)).reasons, isEmpty);
    });

    test('a golden-duck risk can only strike the first ball', () {
      final opener = teamA().players.first;
      final form = {opener.id: const FormModifier(goldenDuckChance: 1.0)};
      final i = inn([Outcome.dot], form: form);
      expect(i.contextFor(0).forcedWicketChance, 1.0);
      i.scoreOf(opener).balls = 1;
      expect(i.contextFor(0).forcedWicketChance, 0);
      // With the real engine the forced chance becomes a wicket.
      final real = Innings(teamA(), teamB(), MatchEnvironment(Pitch.neutral, 20), SimulationCore(Random(1)), form: form);
      expect(real.playBall().result.isWicket, isTrue);
    });
  });

  test('V3.3 matches still look like real T20 cricket', () {
    final plan = BowlingPlan.same(rotate(redFive));
    final red = redWithPlan(plan);
    final totals = <int>[], wkts = <int>[];
    final tags = <String, int>{};
    for (var seed = 0; seed < 300; seed++) {
      final m = CricketMatch(teamA(), red, MatchEnvironment(Pitch.values[seed % 4], 20), SimulationCore(Random(seed)));
      m.playAll();
      totals.add(m.first.runs);
      wkts.add(m.first.wickets);
      for (final d in [...m.first.deliveries, ...m.second!.deliveries]) {
        for (final t in d.result.tags) {
          tags[t] = (tags[t] ?? 0) + 1;
        }
      }
    }
    final avg = totals.reduce((a, b) => a + b) / totals.length;
    final avgW = wkts.reduce((a, b) => a + b) / wkts.length;
    // ignore: avoid_print
    print('V3.3 first innings: average ${avg.toStringAsFixed(1)} runs, ${avgW.toStringAsFixed(1)} wickets; '
        'range ${totals.reduce(min)}-${totals.reduce(max)}; rules fired: $tags');
    final allOut = wkts.where((w) => w == 10).length / wkts.length;
    // Modern IPL level (owner's choice): about 185 on average, rarely all out.
    expect(avg, inInclusiveRange(170, 200));
    expect(avgW, inInclusiveRange(3.5, 7));
    expect(allOut, lessThan(0.15));
  });
}
