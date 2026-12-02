import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ipl_app/auction/auction.dart';
import 'package:ipl_app/auction/auction_league.dart';
import 'package:ipl_app/engine/engine.dart';
import 'package:ipl_app/screens/auction_league_screen.dart';
import 'package:ipl_app/screens/auction_match_screen.dart';
import 'package:ipl_app/screens/auction_screen.dart';

import '../engine/helpers.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
    'ten teams each play nine distinct opponents and every result is counted once',
    () {
      final teams = [
        for (var i = 0; i < 10; i++)
          AuctionTeam('team$i', 'Team $i', 0)
            ..squad.addAll([
              for (var j = 0; j < 11; j++) Purchase(fake('player_${i}_$j'), 0),
            ]),
      ];
      final league = AuctionLeague(teams, teams.first);
      expect(league.rounds, hasLength(9));
      expect(league.fixtures, hasLength(45));
      for (final round in league.rounds) {
        expect(round.expand((f) => [f.home, f.away]).toSet(), hasLength(10));
      }
      for (final team in teams) {
        expect(
          league.fixtures
              .where((f) => f.includes(team))
              .map((f) => f.opponentOf(team))
              .toSet(),
          hasLength(9),
        );
      }

      while (league.completed < 45) {
        final fixture = league.nextPlayerFixture!;
        final xi = Squad(
          teams.first.name,
          teams.first.squad.map((p) => p.player).toList(),
        );
        final match = league.startPlayerMatch(fixture, xi);
        expect(league.matchInProgress(fixture), same(match));
        expect(
          () => league.completePlayerMatch(fixture, match),
          throwsStateError,
        );
        match.playAll();
        league.completePlayerMatch(fixture, match);
        league.completePlayerMatch(fixture, match);
        league.simulateNextAiRound();
      }
      expect(league.completed, 45);
      final seeds = league.standings.take(4).map((row) => row.team).toList();
      expect(league.playoffFixtures.map((fixture) => fixture.home), [
        seeds[0],
        seeds[2],
      ]);
      expect(league.playoffFixtures.map((fixture) => fixture.away), [
        seeds[1],
        seeds[3],
      ]);
      for (var i = 0; i < 4; i++) {
        final fixture = league.nextPlayerFixture;
        if (fixture == null) {
          league.simulateNextAiPlayoff();
        } else {
          final xi = Squad(
            league.human.name,
            league.human.squad.map((p) => p.player).toList(),
          );
          final match = league.startPlayerMatch(fixture, xi)..playAll();
          league.completePlayerMatch(fixture, match);
        }
      }
      expect(
        league.playoffFixtures.map((fixture) => fixture.stage),
        PlayoffStage.values,
      );
      expect(league.champion, isNotNull);
      final restored = AuctionLeague.fromJson(
        jsonDecode(jsonEncode(league.toJson())) as Map<String, dynamic>,
        teams
            .expand((team) => team.squad.map((purchase) => purchase.player))
            .toList(),
      );
      expect(restored.champion?.id, league.champion?.id);
      expect(
        restored.playoffFixtures.map(
          (fixture) => restored.resultOf(fixture)?.summary,
        ),
        league.playoffFixtures.map(
          (fixture) => league.resultOf(fixture)?.summary,
        ),
      );
      expect(league.nextAiRound, isNull);
      expect(league.standings.every((row) => row.played == 9), isTrue);
      expect(
        league.standings.fold(0, (points, row) => points + row.points),
        90,
      );
      for (final row in league.standings) {
        final scores = league.fixtures
            .where((fixture) => fixture.includes(row.team))
            .map((fixture) {
              final result = league.resultOf(fixture)!;
              return fixture.home == row.team
                  ? [
                      result.homeRuns,
                      result.homeBalls,
                      result.awayRuns,
                      result.awayBalls,
                    ]
                  : [
                      result.awayRuns,
                      result.awayBalls,
                      result.homeRuns,
                      result.homeBalls,
                    ];
            })
            .toList();
        int total(int index) =>
            scores.fold(0, (sum, score) => sum + score[index]);
        expect(
          row.netRunRate,
          closeTo(6 * (total(0) / total(1) - total(2) / total(3)), 1e-9),
        );
      }
    },
  );

  testWidgets(
    'offline auction opens a league and records a resumed player fixture',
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
      await tester.tap(find.text('Open offline league'));
      await tester.pumpAndSettle();

      final league = tester
          .widget<AuctionLeagueScreen>(find.byType(AuctionLeagueScreen))
          .league;
      final first = league.nextPlayerFixture!;
      expect(find.text('0 of 45 fixtures completed'), findsOneWidget);
      expect(find.text('Points table'), findsOneWidget);
      await tester.tap(find.text('Simulate AI fixtures · Round 1'));
      await tester.pump();
      expect(find.text('4 of 45 fixtures completed'), findsOneWidget);
      expect(league.resultOf(first), isNull);

      await tester.tap(find.text('Play next fixture'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start match'));
      await tester.pumpAndSettle();
      final match = tester
          .widget<AuctionMatchScreen>(find.byType(AuctionMatchScreen))
          .match;
      expect(match.first.usesPlan, isTrue);
      await tester.tap(find.text('Next ball'));
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resume fixture'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AuctionMatchScreen>(find.byType(AuctionMatchScreen))
            .match,
        same(match),
      );
      expect(match.first.deliveries, hasLength(1));

      final previousBall = match.first.deliveries.single;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        MaterialApp(home: AuctionScreen(players: allPlayers)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resume offline season'));
      await tester.pumpAndSettle();
      final restored = tester
          .widget<AuctionLeagueScreen>(find.byType(AuctionLeagueScreen))
          .league;
      final restoredFixture = restored.nextPlayerFixture!;
      expect(restored.completed, 4);
      await tester.tap(find.text('Resume fixture'));
      await tester.pumpAndSettle();
      final resumedMatch = tester
          .widget<AuctionMatchScreen>(find.byType(AuctionMatchScreen))
          .match;
      expect(
        resumedMatch.first.deliveries.single.result.outcome,
        previousBall.result.outcome,
      );
      expect(
        resumedMatch.first.deliveries.single.scoreAfter,
        previousBall.scoreAfter,
      );

      await tester.tap(find.text('Simulate to end'));
      await tester.pump();
      expect(find.text(resumedMatch.result()!), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('5 of 45 fixtures completed'), findsOneWidget);
      expect(
        restored.resultOf(restoredFixture)?.summary,
        resumedMatch.result(),
      );
      expect(restored.standings.every((row) => row.played == 1), isTrue);
      expect(restored.nextPlayerFixture?.round, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a tied playoff waits for the Super Over and advances its winner',
    (tester) async {
      tester.view.physicalSize = const Size(440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final teams = [
        for (var i = 0; i < 4; i++)
          AuctionTeam('team$i', 'Team $i', 0)
            ..squad.addAll([
              for (var j = 0; j < 11; j++) Purchase(fake('playoff_${i}_$j'), 0),
            ]),
      ];
      final initial = AuctionLeague(teams, teams.first);
      final snapshot = initial.toJson();
      snapshot['results'] = {
        for (final f in initial.fixtures)
          f.id: {
            'summary': 'Complete',
            'score': 'Match complete',
            'homeRuns': f.home.id.compareTo(f.away.id) < 0 ? 180 : 150,
            'awayRuns': f.home.id.compareTo(f.away.id) < 0 ? 150 : 180,
            'homeBalls': 120,
            'awayBalls': 120,
          },
      };
      final league = AuctionLeague.fromJson(
        snapshot,
        teams
            .expand((team) => team.squad.map((purchase) => purchase.player))
            .toList(),
      );
      final fixture = league.nextPlayerFixture!;
      expect(fixture.stage, PlayoffStage.qualifier1);
      final xi = Squad(
        league.human.name,
        league.human.squad.map((p) => p.player).toList(),
      );
      final match = league.startPlayerMatch(fixture, xi)..playAll();
      match.second!
        ..runs = match.first.runs
        ..legalBalls = match.second!.maxBalls;
      await tester.pumpWidget(
        MaterialApp(
          home: AuctionMatchScreen(
            match: match,
            resolveTie: () {
              league.completePlayerMatch(fixture, match);
              return league.resultOf(fixture)!.summary;
            },
          ),
        ),
      );
      expect(league.resultOf(fixture), isNull);
      expect(find.text('Match tied'), findsOneWidget);
      await tester.ensureVisible(find.text('Play Super Over'));
      await tester.tap(find.text('Play Super Over'));
      await tester.pump();
      final result = league.resultOf(fixture)!;
      expect(result.winnerId, isIn([fixture.home.id, fixture.away.id]));
      expect(result.summary, contains('Super Over'));
      expect(find.text(result.summary), findsOneWidget);
      expect(find.text('Play Super Over'), findsNothing);
      expect(league.standings.every((row) => row.played == 3), isTrue);
    },
  );
}
