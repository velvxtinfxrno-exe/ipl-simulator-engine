import 'package:flutter_test/flutter_test.dart';
import 'package:ipl_app/engine/engine.dart';

import 'helpers.dart';

void main() {
  test('the whole database loads', () {
    expect(allPlayers, hasLength(542));
    expect(allPlayers.map((p) => p.id).toSet(), hasLength(542), reason: 'ids are unique');
    expect(allPlayers.every((p) => p.batting != null || p.bowling != null), isTrue);
  });

  test('every rating on every pitch stays within 1-100', () {
    for (final p in allPlayers) {
      for (final pitch in Pitch.values) {
        expect(p.battingOn(pitch), inInclusiveRange(1, 100), reason: p.name);
        expect(p.bowlingOn(pitch), inInclusiveRange(1, 100), reason: p.name);
      }
    }
  });

  test('a neutral pitch gives the rulebook score', () {
    final kohli = byName('Virat Kohli');
    expect(kohli.battingOn(Pitch.neutral), kohli.batting!.score);
    final bumrah = byName('Jasprit Bumrah');
    expect(bumrah.bowlingOn(Pitch.neutral), 98);
  });

  test('pitch preference changes the rating', () {
    // Rashid Khan: 0.46 per over on neutral, 0.48 on spin, 0.43 on flat.
    final rashid = byName('Rashid Khan');
    expect(rashid.bowlingOn(Pitch.spin), greaterThan(rashid.bowlingOn(Pitch.neutral)));
    expect(rashid.bowlingOn(Pitch.flat), lessThan(rashid.bowlingOn(Pitch.neutral)));
  });

  test('players without a profile get the part-timer defaults', () {
    final batOnly = allPlayers.firstWhere((p) => p.bowling == null);
    expect(batOnly.bowlingOn(Pitch.neutral), Cricketer.defaultBowling);
    final bowlOnly = allPlayers.firstWhere((p) => p.batting == null);
    expect(bowlOnly.battingOn(Pitch.neutral), Cricketer.defaultBatting);
  });

  test('2026 auction details are read', () {
    final green = byName('Cameron Green');
    expect(green.auction2026!.baseLakh, 200);
    expect(green.auction2026!.country, 'Australia');
    expect(byName('Virat Kohli').auction2026, isNull, reason: 'retained, so not in the auction');
  });

  test('bowling style decides pace or spin', () {
    expect(byName('Jasprit Bumrah').bowlsPace, isTrue);
    expect(byName('Rashid Khan').bowlsPace, isFalse);
  });
}
