import 'package:flutter/material.dart';

import '../auction/auction.dart';
import '../engine/engine.dart';
import 'auction_match_screen.dart';

const _overseasLimit = 4;

class AuctionLineupScreen extends StatefulWidget {
  const AuctionLineupScreen({
    super.key,
    required this.team,
    required this.opponents,
  });

  final AuctionTeam team;
  final List<AuctionTeam> opponents;

  @override
  State<AuctionLineupScreen> createState() => _AuctionLineupScreenState();
}

class _AuctionLineupScreenState extends State<AuctionLineupScreen> {
  late final _roster = [
    for (final purchase in widget.team.squad) purchase.player,
  ];
  late final _opponents = {
    for (final team in widget.opponents)
      team: _suggestXI(team.squad.map((purchase) => purchase.player)),
  }..removeWhere((_, xi) => xi.length != squadSize);
  late final _xi = _suggestXI(_roster);
  late AuctionTeam? _opponent = _opponents.keys.firstOrNull;
  final _customOvers = <Pitch, List<String>>{};
  Pitch _pitch = Pitch.neutral;

  void _toggle(Cricketer player, bool selected) {
    setState(() {
      if (selected) {
        _xi.add(player);
      } else {
        _xi.remove(player);
      }
      _customOvers.clear();
    });
  }

  void _moveBatter(int from, int to) {
    setState(() => _xi.insert(to, _xi.removeAt(from)));
  }

  @override
  Widget build(BuildContext context) {
    final overseas = _xi.where((player) => player.isOverseas).length;
    final ready = _xi.length == squadSize;
    final overs = ready
        ? {
            for (final pitch in Pitch.values)
              pitch: _customOvers[pitch] ?? _suggestOvers(_xi, pitch),
          }
        : null;
    final plan = overs == null ? null : BowlingPlan(overs);
    String? problem;
    if (!ready) {
      problem = 'Select 11 players from your auction squad.';
    } else if (_opponent == null) {
      problem = 'No AI franchise has enough eligible players for a match.';
    } else {
      try {
        plan!.validate(_xi.map((player) => player.id).toSet());
      } on InvalidBowlingPlan catch (error) {
        problem = error.message;
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Set Playing XI')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                widget.team.name,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text(
                '${_xi.length}/$squadSize selected · $overseas/$_overseasLimit overseas',
              ),
              if (_roster.length < squadSize)
                const Text(
                  'Your auction squad is too small to field a Playing XI.',
                ),
              const SizedBox(height: 16),
              if (_opponents.isNotEmpty)
                DropdownButtonFormField<AuctionTeam>(
                  initialValue: _opponent,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'AI opponent'),
                  items: [
                    for (final team in _opponents.keys)
                      DropdownMenuItem(value: team, child: Text(team.name)),
                  ],
                  onChanged: (team) => setState(() => _opponent = team),
                ),
              DropdownButtonFormField<Pitch>(
                initialValue: _pitch,
                decoration: const InputDecoration(labelText: 'Match pitch'),
                items: [
                  for (final pitch in Pitch.values)
                    DropdownMenuItem(value: pitch, child: Text(pitch.label)),
                ],
                onChanged: (pitch) => setState(() => _pitch = pitch!),
              ),
              const SizedBox(height: 12),
              ExpansionTile(
                title: const Text('Select players'),
                subtitle: const Text(
                  'Changing the XI resets custom bowling plans',
                ),
                initiallyExpanded: !ready,
                children: [
                  for (final player in _roster)
                    CheckboxListTile(
                      title: Text(player.name),
                      subtitle: Text(
                        [
                          if (player.isOverseas) 'Overseas',
                          if (player.bowling != null) 'Bowler',
                        ].join(' · '),
                      ),
                      value: _xi.contains(player),
                      onChanged:
                          _xi.contains(player) ||
                              (!ready &&
                                  (!player.isOverseas ||
                                      overseas < _overseasLimit))
                          ? (selected) => _toggle(player, selected!)
                          : null,
                    ),
                ],
              ),
              ExpansionTile(
                title: const Text('Batting order'),
                children: [
                  for (var i = 0; i < _xi.length; i++)
                    ListTile(
                      leading: Text('${i + 1}'),
                      title: Text(_xi[i].name),
                      subtitle: _xi[i].batting?.positions.isNotEmpty == true
                          ? Text(
                              'Preferred positions ${_xi[i].batting!.positions.join(', ')}',
                            )
                          : null,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Move ${_xi[i].name} up',
                            onPressed: i > 0
                                ? () => _moveBatter(i, i - 1)
                                : null,
                            icon: const Icon(Icons.arrow_upward),
                          ),
                          IconButton(
                            tooltip: 'Move ${_xi[i].name} down',
                            onPressed: i < _xi.length - 1
                                ? () => _moveBatter(i, i + 1)
                                : null,
                            icon: const Icon(Icons.arrow_downward),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if (overs != null)
                ExpansionTile(
                  title: Text('Bowling plan · ${_pitch.label} pitch'),
                  subtitle: const Text(
                    'Up to 4 overs per bowler. No consecutive overs.',
                  ),
                  children: [
                    TextButton(
                      onPressed: _customOvers.containsKey(_pitch)
                          ? () => setState(() => _customOvers.remove(_pitch))
                          : null,
                      child: const Text('Reset this pitch to suggested plan'),
                    ),
                    for (var i = 0; i < t20Overs; i++)
                      DropdownButtonFormField<String>(
                        key: ValueKey((_pitch, i, overs[_pitch]![i])),
                        initialValue: overs[_pitch]![i],
                        isExpanded: true,
                        decoration: InputDecoration(labelText: 'Over ${i + 1}'),
                        items: [
                          for (final player in _xi)
                            DropdownMenuItem(
                              value: player.id,
                              child: Text(
                                player.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (id) => setState(() {
                          _customOvers[_pitch] = [...overs[_pitch]!]..[i] = id!;
                        }),
                      ),
                  ],
                ),
              const SizedBox(height: 16),
              if (problem != null) Text(problem),
              FilledButton(
                onPressed: problem == null ? () => _startMatch(plan!) : null,
                child: const Text('Start match'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _startMatch(BowlingPlan plan) {
    final opponent = _opponent!;
    final away = _opponents[opponent]!;
    final match = CricketMatch(
      Squad(widget.team.name, _xi, plan: plan),
      Squad(
        opponent.name,
        away,
        plan: BowlingPlan({
          for (final pitch in Pitch.values) pitch: _suggestOvers(away, pitch),
        }),
      ),
      MatchEnvironment(_pitch, t20Overs),
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => AuctionMatchScreen(match: match)),
    );
  }
}

List<Cricketer> _suggestXI(Iterable<Cricketer> roster) {
  final attack = roster.where((player) => player.bowling != null).toList()
    ..sort(
      (a, b) =>
          b.bowlingOn(Pitch.neutral).compareTo(a.bowlingOn(Pitch.neutral)),
    );
  final batting = roster.toList()
    ..sort(
      (a, b) =>
          b.battingOn(Pitch.neutral).compareTo(a.battingOn(Pitch.neutral)),
    );
  final selected = <Cricketer>{};
  var overseas = 0;
  for (final player in attack) {
    if (player.isOverseas && overseas == _overseasLimit) continue;
    selected.add(player);
    if (player.isOverseas) overseas++;
    if (selected.length == t20Overs ~/ t20Quota) break;
  }
  for (final player in batting) {
    if (player.isOverseas && overseas == _overseasLimit) continue;
    if (selected.add(player) && player.isOverseas) overseas++;
    if (selected.length == squadSize) break;
  }
  return batting.where(selected.contains).toList();
}

List<String> _suggestOvers(List<Cricketer> xi, Pitch pitch) {
  final attack = [...xi]
    ..sort((a, b) => b.bowlingOn(pitch).compareTo(a.bowlingOn(pitch)));
  final bowlers = attack.take(t20Overs ~/ t20Quota).toList();
  return List.generate(t20Overs, (i) => bowlers[i % bowlers.length].id);
}
