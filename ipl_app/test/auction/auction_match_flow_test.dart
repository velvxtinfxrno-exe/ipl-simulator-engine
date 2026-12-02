import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ipl_app/engine/engine.dart';
import 'package:ipl_app/screens/auction_lineup_screen.dart';
import 'package:ipl_app/screens/auction_match_screen.dart';
import 'package:ipl_app/screens/auction_screen.dart';

import '../engine/helpers.dart';

void main() {
  testWidgets(
    'auction results carry both purchased squads through a T20 match',
    (tester) async {
      tester.view.physicalSize = const Size(440, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(home: AuctionScreen(players: allPlayers)),
      );

      await tester.tap(find.byKey(const Key('pick-csk')));
      await tester.pump();
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish the auction now (AI picks for me)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set Playing XI'));
      await tester.pumpAndSettle();

      final setup = tester.widget<AuctionLineupScreen>(
        find.byType(AuctionLineupScreen),
      );
      await tester.tap(find.text('Batting order'));
      await tester.pumpAndSettle();
      final moveUp = find.byWidgetPredicate(
        (widget) =>
            widget is IconButton &&
            widget.onPressed != null &&
            (widget.tooltip?.endsWith(' up') ?? false),
      );
      final tooltip = tester.widget<IconButton>(moveUp.first).tooltip!;
      final opener = tooltip.substring(
        'Move '.length,
        tooltip.length - ' up'.length,
      );
      await tester.tap(moveUp.first);
      await tester.tap(find.text('Batting order'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Start match'));
      await tester.pumpAndSettle();
      final match = tester
          .widget<AuctionMatchScreen>(find.byType(AuctionMatchScreen))
          .match;
      expect(match.first.batting.players.first.name, opener);
      expect(match.first.batting.players, hasLength(11));
      expect(
        match.first.batting.players.every(
          setup.team.squad.map((p) => p.player).contains,
        ),
        isTrue,
      );
      final opponent = setup.opponents.firstWhere(
        (team) => team.name == match.first.bowling.name,
      );
      expect(match.first.bowling.players, hasLength(11));
      expect(
        match.first.bowling.players.every(
          opponent.squad.map((p) => p.player).contains,
        ),
        isTrue,
      );
      expect(match.first.usesPlan, isTrue);
      expect(match.env.overs, t20Overs);

      await tester.tap(find.text('Next ball'));
      await tester.pump();
      expect(match.first.deliveries, hasLength(1));
      expect(find.byKey(const Key('latest-delivery')), findsOneWidget);

      await tester.tap(find.text('Simulate to end'));
      await tester.pump();
      expect(match.isComplete, isTrue);
      expect(match.second!.usesPlan, isTrue);
      expect(find.text(match.result()!), findsOneWidget);
      expect(find.text('Scorecard'), findsNWidgets(2));
      expect(find.text('Ball-by-ball log'), findsNWidgets(2));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
