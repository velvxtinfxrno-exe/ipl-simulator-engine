import 'package:flutter/material.dart';

import '../auction/auction_league.dart';
import '../engine/engine.dart';
import 'auction_lineup_screen.dart';
import 'auction_match_screen.dart';

class AuctionLeagueScreen extends StatefulWidget {
  const AuctionLeagueScreen({super.key, required this.league});

  final AuctionLeague league;

  @override
  State<AuctionLeagueScreen> createState() => _AuctionLeagueScreenState();
}

class _AuctionLeagueScreenState extends State<AuctionLeagueScreen> {
  @override
  Widget build(BuildContext context) {
    final league = widget.league;
    final next = league.nextPlayerFixture;
    final aiRound = league.nextAiRound;
    final completed = league.completed == league.fixtures.length;

    return Scaffold(
      appBar: AppBar(title: const Text('Offline league')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                league.human.name,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text(
                '${league.completed} of ${league.fixtures.length} fixtures completed',
              ),
              const SizedBox(height: 12),
              if (completed)
                Text(
                  '${league.standings.first.team.name} finishes top of the league',
                )
              else if (next != null) ...[
                Text(
                  'Round ${next.round} · vs ${next.opponentOf(league.human).name}',
                ),
                FilledButton(
                  onPressed: () => _play(next),
                  child: Text(
                    league.matchInProgress(next) == null
                        ? 'Play next fixture'
                        : 'Resume fixture',
                  ),
                ),
              ],
              if (aiRound != null)
                OutlinedButton(
                  onPressed: () => setState(league.simulateNextAiRound),
                  child: Text('Simulate AI fixtures · Round $aiRound'),
                ),
              const SizedBox(height: 16),
              Text(
                'Points table',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: _PointsTable(league: league),
              ),
              const SizedBox(height: 16),
              Text('Fixtures', style: Theme.of(context).textTheme.titleLarge),
              for (final round in league.rounds)
                ExpansionTile(
                  key: PageStorageKey(round.first.round),
                  title: Text('Round ${round.first.round}'),
                  subtitle: Text(
                    '${round.where((fixture) => league.resultOf(fixture) != null).length}/${round.length} completed',
                  ),
                  children: [
                    for (final fixture in round)
                      ListTile(
                        title: Text(
                          '${fixture.home.name} vs ${fixture.away.name}',
                        ),
                        subtitle: Text(
                          league.resultOf(fixture)?.summary ??
                              '${fixture.pitch.label} pitch',
                        ),
                        trailing: Text(league.resultOf(fixture)?.score ?? ''),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _play(LeagueFixture fixture) async {
    final league = widget.league;
    void onComplete(CricketMatch match) =>
        setState(() => league.completePlayerMatch(fixture, match));
    final inProgress = league.matchInProgress(fixture);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => inProgress == null
            ? AuctionLineupScreen(
                team: league.human,
                opponents: [fixture.opponentOf(league.human)],
                fixturePitch: fixture.pitch,
                startFixture: (xi) => league.startPlayerMatch(fixture, xi),
                onFixtureComplete: onComplete,
              )
            : AuctionMatchScreen(match: inProgress, onCompleted: onComplete),
      ),
    );
    if (mounted) setState(() {});
  }
}

class _PointsTable extends StatelessWidget {
  const _PointsTable({required this.league});

  final AuctionLeague league;

  @override
  Widget build(BuildContext context) {
    final standings = league.standings;
    return DataTable(
      columnSpacing: 18,
      columns: [
        const DataColumn(label: Text('Team')),
        for (final label in ['P', 'W', 'L', 'T', 'Pts', 'NRR'])
          DataColumn(label: Text(label), numeric: true),
      ],
      rows: [
        for (final row in standings)
          DataRow(
            cells: [
              DataCell(
                Text(
                  row.team == league.human
                      ? '${row.team.name} (you)'
                      : row.team.name,
                ),
              ),
              DataCell(Text('${row.played}')),
              DataCell(Text('${row.won}')),
              DataCell(Text('${row.lost}')),
              DataCell(Text('${row.tied}')),
              DataCell(Text('${row.points}')),
              DataCell(Text(row.netRunRate.toStringAsFixed(3))),
            ],
          ),
      ],
    );
  }
}
