import 'package:flutter/material.dart';

import '../engine/engine.dart';

class AuctionMatchScreen extends StatefulWidget {
  const AuctionMatchScreen({
    super.key,
    required this.match,
    this.onCompleted,
    this.onProgress,
    this.resolveTie,
  });

  final CricketMatch match;
  final ValueChanged<CricketMatch>? onCompleted;
  final VoidCallback? onProgress;
  final String Function()? resolveTie;

  @override
  State<AuctionMatchScreen> createState() => _AuctionMatchScreenState();
}

class _AuctionMatchScreenState extends State<AuctionMatchScreen> {
  String? _tieResult;

  bool get _needsSuperOver {
    final match = widget.match;
    return widget.resolveTie != null &&
        match.isComplete &&
        match.first.runs == match.second!.runs &&
        _tieResult == null;
  }

  void _advance(VoidCallback play) {
    final match = widget.match;
    if (match.isComplete) return;
    setState(play);
    if (match.isComplete && !_needsSuperOver) {
      widget.onCompleted?.call(match);
    } else {
      widget.onProgress?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final match = widget.match;
    final current = match.current;
    final lastInnings = current.deliveries.isEmpty ? match.first : current;
    final latest = lastInnings.deliveries.lastOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Auction match')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                '${match.first.batting.name} vs ${match.first.bowling.name}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text('${match.env.matchType} · ${match.env.pitch.label} pitch'),
              const SizedBox(height: 12),
              _InningsCard(innings: match.first),
              if (match.second case final chase?) _InningsCard(innings: chase),
              const SizedBox(height: 12),
              if ((_tieResult ?? match.result()) case final result?)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    result,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () => _advance(match.playBall),
                      child: const Text('Next ball'),
                    ),
                    OutlinedButton(
                      onPressed: () => _advance(match.playOver),
                      child: const Text('Next over'),
                    ),
                    OutlinedButton(
                      onPressed: () => _advance(match.playAll),
                      child: const Text('Simulate to end'),
                    ),
                  ],
                ),
              if (_needsSuperOver)
                FilledButton(
                  onPressed: () =>
                      setState(() => _tieResult = widget.resolveTie!()),
                  child: const Text('Play Super Over'),
                ),
              if (latest != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    '${lastInnings.batting.name} · ${_deliveryText(latest)}',
                    key: const Key('latest-delivery'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InningsCard extends StatelessWidget {
  const _InningsCard({required this.innings});

  final Innings innings;

  @override
  Widget build(BuildContext context) {
    final target = innings.target;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              title: Text(innings.batting.name),
              subtitle: Text(
                [
                  '${innings.oversText} overs',
                  if (target != null) 'Target $target',
                ].join(' · '),
              ),
              trailing: Text(
                '${innings.runs}/${innings.wickets}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            ExpansionTile(
              key: PageStorageKey('scorecard-${innings.batting.name}'),
              title: const Text('Scorecard'),
              children: [
                for (final player in innings.batting.players)
                  ListTile(
                    dense: true,
                    title: Text(player.name),
                    trailing: Text(_batterLine(innings.batters[player.id])),
                  ),
                if (innings.bowlers.isNotEmpty)
                  const ListTile(title: Text('Bowling figures')),
                for (final entry in innings.bowlers.entries)
                  ListTile(
                    dense: true,
                    title: Text(innings.bowling.byId(entry.key).name),
                    trailing: Text(
                      '${entry.value.wickets}/${entry.value.runs} · ${entry.value.overs} ov',
                    ),
                  ),
              ],
            ),
            if (innings.deliveries.isNotEmpty)
              ListTile(
                title: const Text('Ball-by-ball log'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  showDragHandle: true,
                  builder: (_) => SafeArea(
                    child: ListView.builder(
                      itemCount: innings.deliveries.length,
                      itemBuilder: (_, index) {
                        final ball = innings
                            .deliveries[innings.deliveries.length - 1 - index];
                        return ListTile(
                          dense: true,
                          title: Text(_deliveryText(ball)),
                          trailing: Text(ball.scoreAfter),
                        );
                      },
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _batterLine(BatterScore? score) => score == null
    ? 'Did not bat'
    : '${score.runs}${score.out ? '' : '*'} (${score.balls})';

String _deliveryText(Delivery delivery) {
  final ball = delivery.result;
  return '${delivery.label} · ${ball.bowler.name} to ${ball.batter.name} · ${ball.outcome.label}';
}
