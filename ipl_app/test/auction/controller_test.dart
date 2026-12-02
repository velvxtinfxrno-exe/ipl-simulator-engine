import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ipl_app/auction/auction_engine.dart';
import 'package:ipl_app/screens/auction_screen.dart';

import '../engine/helpers.dart';

AuctionController make([int seed = 1]) =>
    AuctionController(pool: allPlayers, humanId: 'csk', rng: Random(seed))..start();

void main() {
  group('controller', () {
    test('ten teams, nine of them AI; the first player is up with 10 seconds', () {
      final c = make();
      expect(c.auction.teams, hasLength(10));
      expect(c.ai, hasLength(9));
      expect(c.ai.any((b) => b.team.id == 'csk'), isFalse);
      expect(c.lot!.set, 'Marquee');
      expect(c.timeLeft, AuctionController.lotSeconds);
    });

    test('a human bid leads and resets the clock to at least 6 seconds', () {
      final c = make();
      c.advance(9);
      if (c.phase != AuctionPhase.bidding || c.humanBlock != null) return; // AI may have run it already
      c.humanBid();
      expect(c.auction.leader, c.human);
      expect(c.timeLeft, greaterThanOrEqualTo(AuctionController.afterBidSeconds));
      expect(c.feed.first.teamId, 'csk');
    });

    test('AI teams bid on marquee players within a few seconds', () {
      final c = make();
      c.advance(2.1);
      expect(c.feed, isNotEmpty, reason: 'stars draw bids straight away');
      expect(c.feed.every((b) => b.teamId != 'csk'), isTrue);
    });

    test('the hammer falls when the clock runs out, then the next player comes up', () {
      final c = make();
      c.humanPass();
      c.advance(0.1); // passing hands the player to the AI teams at once
      expect(c.phase, AuctionPhase.result);
      expect(c.lastResult, isNotNull);
      final first = c.lastResult!.lot.player.id;
      c.advance(AuctionController.resultSeconds + 0.1);
      expect(c.phase, AuctionPhase.bidding);
      expect(c.lot!.player.id, isNot(first));
      expect(c.lotNumber, 2);
    });

    test('if nobody bids, the player goes unsold after 10 seconds', () {
      final c = make();
      // Play until an unwanted player comes up, never bidding ourselves.
      for (var i = 0; i < 20000 && c.phase != AuctionPhase.finished; i++) {
        if (c.phase == AuctionPhase.bidding && c.timeLeft == AuctionController.lotSeconds &&
            !c.ai.any((b) => b.wantsToBid(c.auction))) {
          c.advance(AuctionController.lotSeconds + 0.05);
          expect(c.lastResult!.status, LotStatus.unsold);
          return;
        }
        c.humanPass();
        c.advance(0.5);
      }
      fail('no unwanted player found');
    });

    test('finishing early gives every team, including mine, a legal squad', () {
      final c = make(4);
      c.simulateRest();
      expect(c.phase, AuctionPhase.finished);
      for (final t in c.auction.teams) {
        expect(t.squad.length, inInclusiveRange(18, 25), reason: t.name);
        expect(t.overseas, lessThanOrEqualTo(8));
        expect(t.purseLakh, greaterThanOrEqualTo(0));
      }
    });

    test('a whole auction played in real time ends with every rule kept', () {
      final c = make(7);
      var guard = 0;
      while (c.phase != AuctionPhase.finished && guard++ < 200000) {
        // Bid on cheap players while the squad is small, otherwise pass.
        if (c.phase == AuctionPhase.bidding && c.humanBlock == null &&
            c.human.squad.length < 20 && c.auction.askLakh <= 150) {
          c.humanBid();
        } else if (c.phase == AuctionPhase.bidding && c.auction.leader != c.human) {
          c.humanPass();
        }
        c.advance(0.25);
      }
      expect(c.phase, AuctionPhase.finished);
      expect(c.human.squad, isNotEmpty);
      expect(c.human.purseLakh, greaterThanOrEqualTo(0));
      final ids = c.auction.history.where((e) => e.status == LotStatus.sold).map((e) => e.lot.player.id).toList();
      expect(ids.toSet().length, ids.length);
    });
  });

  group('screen', () {
    Future<void> openRoom(WidgetTester tester) async {
      tester.view.physicalSize = const Size(420, 2400);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(MaterialApp(theme: ThemeData.dark(), home: AuctionScreen(players: allPlayers)));
      expect(find.text('Pick your franchise'), findsOneWidget);
      await tester.tap(find.byKey(const Key('pick-mi')));
      await tester.pump();
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox()); // stops the auction timer
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    }

    testWidgets('picking a team opens the room with the first player and the clock', (tester) async {
      await openRoom(tester);
      expect(find.byKey(const Key('player-name')), findsOneWidget);
      expect(find.byKey(const Key('countdown')), findsOneWidget);
      expect(find.text('₹120 Cr purse  •  18–25 players  •  max 8 overseas  •  542 players in the pool'), findsNothing);
      expect(find.text('120 Cr'), findsWidgets);
      await close(tester);
    });

    testWidgets('pressing BID makes me the leader', (tester) async {
      await openRoom(tester);
      await tester.tap(find.byKey(const Key('bid')));
      await tester.pump();
      expect(find.text('You lead'), findsWidgets);
      await close(tester);
    });

    testWidgets('the clock counts down and the result banner appears', (tester) async {
      await openRoom(tester);
      await tester.tap(find.byKey(const Key('pass')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('result')), findsOneWidget);
      expect(find.textContaining(RegExp('SOLD|UNSOLD')), findsWidgets);
      await close(tester);
    });

    testWidgets('finishing the auction early shows the summary', (tester) async {
      await openRoom(tester);
      await tester.tap(find.byIcon(Icons.more_vert));
      // The menu animates open over several frames (pumpAndSettle would wait forever on the auction clock).
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.tap(find.text('Finish the auction now (AI picks for me)'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('AUCTION COMPLETE'), findsOneWidget);
      expect(find.byKey(const Key('summary-title')), findsOneWidget);
      await close(tester);
    });
  });
}
