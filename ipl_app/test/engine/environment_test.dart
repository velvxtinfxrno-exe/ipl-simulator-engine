import 'package:flutter_test/flutter_test.dart';
import 'package:ipl_app/engine/engine.dart';

void main() {
  group('overs (boundary values)', () {
    for (final (overs, ok) in [(0, false), (1, true), (2, true), (20, true), (49, true), (50, true), (51, false), (-1, false)]) {
      test('$overs overs ${ok ? 'accepted' : 'rejected'}', () {
        if (ok) {
          expect(validateOvers(overs), overs);
        } else {
          expect(() => validateOvers(overs), throwsA(isA<InvalidMatchSetting>()));
        }
      });
    }

    test('whole-number doubles and numeric text are accepted', () {
      expect(validateOvers(20.0), 20);
      expect(validateOvers(' 20 '), 20);
    });

    for (final bad in [20.5, double.infinity, double.nan, 'twenty', '', null, true]) {
      test('$bad is rejected', () => expect(() => validateOvers(bad), throwsA(isA<InvalidMatchSetting>())));
    }
  });

  group('pitches', () {
    test('the four rulebook pitches parse in any case', () {
      expect(Pitch.parse('Neutral'), Pitch.neutral);
      expect(Pitch.parse(' FLAT '), Pitch.flat);
      expect(Pitch.parse('pace'), Pitch.pace);
      expect(Pitch.parse('Spin'), Pitch.spin);
    });

    test('unknown pitches are rejected', () {
      for (final bad in ['green', 'dusty', '', 'grass']) {
        expect(() => Pitch.parse(bad), throwsA(isA<InvalidMatchSetting>()));
      }
    });

    test('weights line up with the outcomes', () {
      for (final p in Pitch.values) {
        expect(p.weights, hasLength(Outcome.values.length));
      }
    });

    test('flat pitch has the most boundaries, pace pitch the most wickets', () {
      double w(Pitch p, Outcome o) => p.weights[o.index];
      for (final p in Pitch.values) {
        expect(w(Pitch.flat, Outcome.six), greaterThanOrEqualTo(w(p, Outcome.six)));
        expect(w(Pitch.pace, Outcome.wicket), greaterThanOrEqualTo(w(p, Outcome.wicket)));
      }
    });

    test('environment weights are a copy', () {
      final env = MatchEnvironment(Pitch.flat, 20);
      env.weights[0] = 999;
      expect(env.weights[0], Pitch.flat.weights[0]);
    });
  });

  test('match type', () {
    expect(MatchEnvironment(Pitch.neutral, 20).matchType, 'T20');
    expect(MatchEnvironment(Pitch.neutral, 50).matchType, 'One-Day');
    expect(MatchEnvironment(Pitch.neutral, 10).matchType, '10-over');
  });
}
