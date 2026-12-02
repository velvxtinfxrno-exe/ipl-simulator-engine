import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ipl_app/auction/auction_engine.dart';
import 'package:ipl_app/engine/engine.dart';

import '../engine/helpers.dart';

const rules = AuctionRules();

List<AuctionTeam> teams(int n, [int purse = 12000]) =>
    [for (var i = 0; i < n; i++) AuctionTeam('t$i', 'Team $i', purse)];

Cricketer indian(String id) => fake(id);
Cricketer overseas(String id) => Cricketer(id: id, name: id, batting: fake(id).batting, country: 'Australia');

/// An auction with the given players at the given base price.
Auction simple(List<AuctionTeam> t, List<Cricketer> players, {int base = 30}) =>
    Auction(t, [for (final p in players) Lot(p, 'Test', base)]);

void main() {
  group('rules', () {
    test('bid steps', () {
      expect([rules.nextBid(30), rules.nextBid(95), rules.nextBid(100), rules.nextBid(190), rules.nextBid(200),
          rules.nextBid(480), rules.nextBid(500), rules.nextBid(1800)], [35, 100, 110, 200, 220, 500, 525, 1825]);
    });

    test('base price: the official 2026 base, otherwise from the model price', () {
      expect(rules.basePrice(byName('Cameron Green')), 200);
      expect(rules.basePrice(byName('Prashant Veer')), 30);
      expect(rules.basePrice(byName('Virat Kohli')), 200, reason: 'retained star, model price 8.4 Cr');
      expect(rules.basePrice(fake('nobody')), 30);
    });

    test('money is written the way people say it', () {
      expect([formatLakh(30), formatLakh(95), formatLakh(100), formatLakh(150), formatLakh(1825), formatLakh(2775)],
          ['30 L', '95 L', '1 Cr', '1.5 Cr', '18.25 Cr', '27.75 Cr']);
    });
  });

  group('bidding', () {
    test('first bid is the base price, then the bid steps up', () {
      final t = teams(2);
      final a = simple(t, [indian('a')], base: 50);
      a.nextLot();
      expect(a.askLakh, 50);
      a.bid(t[0]);
      expect((a.bidLakh, a.leader), (50, t[0]));
      expect(a.askLakh, 55);
      a.bid(t[1]);
      expect(a.bidLakh, 55);
    });

    test('the leader cannot outbid themselves', () {
      final t = teams(2);
      final a = simple(t, [indian('a')]);
      a.nextLot();
      a.bid(t[0]);
      expect(a.blockFor(t[0]), BidBlock.alreadyLeading);
      expect(() => a.bid(t[0]), throwsStateError);
    });

    test('sold: the purse goes down and the player joins the squad', () {
      final t = teams(2);
      final a = simple(t, [indian('a')], base: 100);
      a.nextLot();
      a.bid(t[1]);
      final e = a.hammer();
      expect((e.status, e.team, e.priceLakh), (LotStatus.sold, t[1], 100));
      expect(t[1].purseLakh, 11900);
      expect(t[1].squad.single.player.id, 'a');
    });

    test('unsold players come back once in an accelerated round', () {
      final t = teams(2);
      final a = simple(t, [indian('a'), indian('b')]);
      a.nextLot();
      a.hammer(); // a unsold
      a.nextLot();
      a.bid(t[0]);
      a.hammer(); // b sold
      expect(a.isFinished, isFalse);
      expect(a.nextLot()!.player.id, 'a');
      expect(a.acceleratedRound, isTrue);
      a.hammer(); // unsold again: gone for good
      expect(a.nextLot(), isNull);
      expect(a.isFinished, isTrue);
    });

    test('a full squad cannot bid', () {
      final t = teams(2);
      final a = simple(t, [for (var i = 0; i < 26; i++) indian('p$i')]);
      for (var i = 0; i < 25; i++) {
        a.nextLot();
        a.bid(t[0]);
        a.hammer();
      }
      a.nextLot();
      expect(a.blockFor(t[0]), BidBlock.squadFull);
      expect(a.canBid(t[1]), isTrue);
    });

    test('at most 8 overseas players', () {
      final t = teams(2);
      final a = simple(t, [for (var i = 0; i < 9; i++) overseas('o$i'), indian('i')]);
      for (var i = 0; i < 8; i++) {
        a.nextLot();
        a.bid(t[0]);
        a.hammer();
      }
      a.nextLot();
      expect(a.blockFor(t[0]), BidBlock.overseasFull);
      a.hammer();
      a.nextLot();
      expect(a.canBid(t[0]), isTrue, reason: 'Indian players are fine');
    });

    test('overseas players are capped at 18 crore', () {
      final t = teams(2);
      final a = simple(t, [overseas('o')], base: 1800);
      a.nextLot();
      a.bid(t[0]);
      expect(a.bidLakh, 1800);
      expect(a.blockFor(t[1]), BidBlock.overseasCap);
    });

    test('a team must keep enough to reach 18 players at the minimum price', () {
      final t = teams(2, 1000); // 10 crore
      final a = simple(t, [indian('star')], base: 500);
      a.nextLot();
      // 17 more players at 30 lakh = 510 lakh must stay in the purse: max bid 490.
      expect(a.maxBidFor(t[0]), 490);
      expect(a.blockFor(t[0]), BidBlock.notEnoughPurse);
    });
  });

  group('valuation', () {
    test('values add up to the money teams plan to spend', () {
      final v = Valuation.forRoom(allPlayers, slots: 250, totalPurseLakh: 120000);
      final top = v.values.toList()..sort((a, b) => b.compareTo(a));
      expect(top.take(250).reduce((a, b) => a + b), closeTo(0.92 * 120000, 1));
    });

    test('stars are worth more than fringe players', () {
      final v = Valuation.forRoom(allPlayers, slots: 250, totalPurseLakh: 120000);
      expect(v['jasprit_bumrah']!, greaterThan(v['prashant_veer']! * 3));
      expect(v['rashid_khan']!, greaterThan(500));
    });

    test('roles', () {
      expect(roleOf(byName('Jasprit Bumrah')), Role.pace);
      expect(roleOf(byName('Rashid Khan')), Role.spin);
      expect(roleOf(byName('Hardik Pandya')), Role.allRounder);
      expect(roleOf(byName('Virat Kohli')), Role.batter);
    });
  });

  test('a full 10-team AI mega auction obeys every rule and looks real', () {
    final summary = <String>[];
    for (final seed in [1, 2, 3]) {
      final rng = Random(seed);
      final t = teams(10);
      final value = Valuation.forRoom(allPlayers, slots: 250, totalPurseLakh: 10 * rules.purseLakh);
      final a = Auction.mega(t, allPlayers, value, rng: rng);
      final bidders = [for (var i = 0; i < 10; i++) AiBidder(t[i], Style.values[i % 3], value, rng)];
      runAiAuction(a, bidders, rng);

      expect(a.isFinished, isTrue);
      final sold = a.history.where((e) => e.status == LotStatus.sold).toList();
      final ids = sold.map((e) => e.lot.player.id).toList();
      expect(ids.toSet().length, ids.length, reason: 'nobody is sold twice');
      for (final team in t) {
        expect(team.squad.length, inInclusiveRange(rules.minSquad, rules.maxSquad), reason: team.name);
        expect(team.overseas, lessThanOrEqualTo(rules.maxOverseas));
        expect(team.purseLakh, greaterThanOrEqualTo(0));
        expect(team.purseLakh + team.squad.fold<int>(0, (s, p) => s + p.priceLakh), rules.purseLakh);
        for (final r in Role.values) {
          expect(team.count(r), greaterThanOrEqualTo(roleTargets[r]!.$2), reason: '${team.name} ${r.name}: squad ${team.squad.length}, purse ${team.purseLakh}, seed $seed');
        }
      }
      for (final e in sold) {
        if (e.lot.player.isOverseas) expect(e.priceLakh, lessThanOrEqualTo(rules.overseasCapLakh));
        expect(e.priceLakh, greaterThanOrEqualTo(e.lot.baseLakh));
      }
      final spent = t.fold<int>(0, (s, x) => s + rules.purseLakh - x.purseLakh);
      final top = [...sold]..sort((x, y) => y.priceLakh.compareTo(x.priceLakh));
      summary.add('seed $seed: ${sold.length} sold, ${formatLakh(spent)} of ${formatLakh(10 * rules.purseLakh)} spent; '
          'top: ${top.take(5).map((e) => '${e.lot.player.name} ${formatLakh(e.priceLakh)}').join(', ')}; '
          'squads ${t.map((x) => x.squad.length).join('/')}');
      expect(spent / (10 * rules.purseLakh), greaterThan(0.75), reason: 'teams spend most of their money');
    }
    // ignore: avoid_print
    print(summary.join('\n'));
  });
}
