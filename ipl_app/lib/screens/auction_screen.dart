import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auction/auction_engine.dart';
import '../auction/auction_league.dart';
import '../engine/engine.dart';
import '../online/room_backend.dart';
import 'auction_league_screen.dart';
import 'auction_lineup_screen.dart';
import 'online_auction_screen.dart';

const _seasonKey = 'offline-auction-season';

const _bg = Color(0xFF0E1116);
const _card = Color(0xFF171B22);
const _line = Color(0xFF262C36);
const _gold = Color(0xFFFFC23D);
const _sold = Color(0xFF3DDC84);
const _unsold = Color(0xFFFF5C5C);
const _muted = Color(0xFF8B95A5);

String pretty(String code) =>
    code.split('_').map((w) => w.isEmpty ? w : w[0] + w.substring(1).toLowerCase()).join(' ');

String roleLabel(Role r) => switch (r) {
      Role.batter => 'Batter',
      Role.allRounder => 'All-rounder',
      Role.pace => 'Fast bowler',
      Role.spin => 'Spinner',
    };

String blockText(BidBlock b) => switch (b) {
      BidBlock.notOpen => '',
      BidBlock.alreadyLeading => 'You lead',
      BidBlock.squadFull => 'Squad full',
      BidBlock.overseasFull => '8 overseas already',
      BidBlock.overseasCap => 'Overseas cap 18 Cr',
      BidBlock.notEnoughPurse => 'Not enough purse',
    };

/// The Auction tab: pick a team, then bid live against nine AI teams.
class AuctionScreen extends StatefulWidget {
  const AuctionScreen({super.key, this.players, this.backend});

  /// Players to auction; loaded from the app's data when not given (tests pass them in).
  final List<Cricketer>? players;

  /// Online rooms backend (tests pass an in-memory one; the app uses Firestore).
  final RoomBackend? backend;

  @override
  State<AuctionScreen> createState() => _AuctionScreenState();
}

class _AuctionScreenState extends State<AuctionScreen> {
  List<Cricketer>? _pool;
  AuctionController? _c;
  AuctionLeague? _league;
  Timer? _timer;
  Future<void> _pendingSave = Future.value();
  String? _error;

  @override
  void initState() {
    super.initState();
    _pool = widget.players;
    unawaited(_restoreLeague());
  }

  Future<void> _restoreLeague() async {
    try {
      final players = _pool ?? await loadPlayers();
      if (!mounted) return;
      setState(() => _pool = players);
      final preferences = await SharedPreferences.getInstance();
      final saved = preferences.getString(_seasonKey);
      if (!mounted || saved == null || _league != null) return;
      final league = AuctionLeague.fromJson(jsonDecode(saved) as Map<String, dynamic>, players);
      setState(() => _league = league);
    } catch (error) {
      if (!mounted) return;
      if (_pool == null) {
        setState(() => _error = '$error');
      } else {
        _showSaveIssue('The saved season could not be opened.');
      }
    }
  }

  void _showSaveIssue(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _saveLeague() {
    final snapshot = jsonEncode(_league!.toJson());
    _pendingSave = _pendingSave.then((_) async {
      try {
        final preferences = await SharedPreferences.getInstance();
        if (!await preferences.setString(_seasonKey, snapshot)) {
          throw StateError('Season write failed.');
        }
      } catch (_) {
        if (mounted) _showSaveIssue('Could not save the offline season.');
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c?.dispose();
    super.dispose();
  }

  void _begin(String teamId) {
    final c = AuctionController(pool: _pool!, humanId: teamId)..start();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) => c.advance(0.1));
    setState(() => _c = c);
  }

  void _restart() {
    _timer?.cancel();
    _c?.dispose();
    setState(() {
      _c = null;
    });
  }

  void _openLeague() {
    final controller = _c!;
    try {
      if (_league?.human != controller.human) {
        _league = AuctionLeague(controller.auction.teams, controller.human);
        _saveLeague();
      }
      _resumeLeague();
    } on InvalidSquad catch (error) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  void _resumeLeague() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AuctionLeagueScreen(league: _league!, onChanged: _saveLeague),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: _error != null
            ? Center(child: Text('Could not load players: $_error'))
            : _pool == null
                ? const Center(child: CircularProgressIndicator(color: _gold))
                : _c == null
                    ? _TeamPicker(
                        onPick: _begin,
                        players: _pool!.length,
                        onResume: _league == null ? null : _resumeLeague,
                        onOnline: () => Navigator.of(context).push(MaterialPageRoute<void>(
                            builder: (_) => OnlineAuctionScreen(players: _pool!, backend: widget.backend))),
                      )
                    : AnimatedBuilder(
                        animation: _c!,
                        builder: (context, _) => _c!.phase == AuctionPhase.finished
                            ? AuctionSummary(
                                c: _c!,
                                onRestart: _restart,
                                onOpenLeague: _openLeague,
                                onSetLineup: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => AuctionLineupScreen(
                                      team: _c!.human,
                                      opponents: _c!.auction.teams.where((team) => team.id != _c!.humanId).toList(),
                                    ),
                                  ),
                                ),
                              )
                            : LiveRoom(c: _c!, onRestart: _restart),
                      ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Team picker
// ---------------------------------------------------------------------------

class _TeamPicker extends StatelessWidget {
  const _TeamPicker({required this.onPick, required this.players, required this.onOnline, this.onResume});
  final void Function(String) onPick;
  final VoidCallback onOnline;
  final VoidCallback? onResume;
  final int players;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text('MEGA AUCTION', style: TextStyle(color: _gold, letterSpacing: 3, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            if (onResume != null)
              FilledButton(onPressed: onResume, child: const Text('Resume offline season')),
            const Text('Pick your franchise', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('₹120 Cr purse  •  18–25 players  •  max 8 overseas  •  $players players in the pool',
                style: const TextStyle(color: _muted)),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final f in franchises)
                  SizedBox(
                    width: 160,
                    child: Material(
                      color: _card,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        key: Key('pick-${f.id}'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => onPick(f.id),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(children: [
                            _Badge(f),
                            const SizedBox(width: 10),
                            Expanded(child: Text(f.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              key: const Key('play-online'),
              icon: const Icon(Icons.group),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20)),
              onPressed: onOnline,
              label: const Text('Play online with friends'),
            ),
            const SizedBox(height: 28),
            const Text(
              'Nine AI teams bid against you. Each player is on the clock for 10 seconds; every bid puts '
              'it back to 6. Pass to skip a player you do not want.',
              style: TextStyle(color: _muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            const Text('Career stats: data from Cricsheet (cricsheet.org).', style: TextStyle(color: _muted, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.f, {this.size = 36});
  final Franchise f;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: f.color, borderRadius: BorderRadius.circular(size / 4)),
        child: FittedBox(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Text(f.short, style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
          ),
        ),
      );
}

// ---------------------------------------------------------------------------
// Live room
// ---------------------------------------------------------------------------

class LiveRoom extends StatelessWidget {
  const LiveRoom({super.key, required this.c, required this.onRestart});
  final AuctionView c;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 900;
      final main = [
        _TopBar(c: c, onRestart: onRestart),
        const SizedBox(height: 12),
        _PlayerCard(c: c),
        const SizedBox(height: 12),
        _BidPanel(c: c),
      ];
      final side = [
        _Feed(c: c),
        const SizedBox(height: 12),
        _Teams(c: c),
        const SizedBox(height: 12),
        _MySquad(c: c),
      ];
      if (wide) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 3, child: ListView(children: main)),
            const SizedBox(width: 16),
            Expanded(flex: 2, child: ListView(children: side)),
          ]),
        );
      }
      return ListView(padding: const EdgeInsets.all(16), children: [...main, const SizedBox(height: 12), ...side]);
    });
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.c, required this.onRestart});
  final AuctionView c;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final me = c.human;
    final f = franchise(me.id);
    return Row(children: [
      _Badge(f, size: 40),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(formatLakh(me.purseLakh),
              key: const Key('my-purse'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          Text('${me.squad.length}/25 players  •  ${me.overseas}/8 overseas${c.subtitle == null ? '' : '  •  ${c.subtitle}'}',
              style: const TextStyle(color: _muted, fontSize: 12)),
        ]),
      ),
      PopupMenuButton<String>(
        icon: const Icon(Icons.more_vert),
        onSelected: (v) {
          if (v == 'sim') c.simulateRest();
          if (v == 'quit') onRestart();
        },
        itemBuilder: (_) => [
          if (c.canFinishEarly)
            const PopupMenuItem(value: 'sim', child: Text('Finish the auction now (AI picks for me)')),
          PopupMenuItem(value: 'quit', child: Text(c.canFinishEarly ? 'Leave and pick another team' : 'Leave the room')),
        ],
      ),
    ]);
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.title});
  final Widget child;
  final String? title;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != null) ...[
            Text(title!.toUpperCase(), style: const TextStyle(color: _muted, fontSize: 11, letterSpacing: 1.5)),
            const SizedBox(height: 10),
          ],
          child,
        ]),
      );
}

class _PlayerCard extends StatelessWidget {
  const _PlayerCard({required this.c});
  final AuctionView c;

  @override
  Widget build(BuildContext context) {
    final lot = c.lot ?? c.lastResult?.lot;
    if (lot == null) return const SizedBox.shrink();
    final p = lot.player;
    final bat = p.batting, bowl = p.bowling;
    return _Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('${lot.set}  •  Player ${c.lotNumber}${c.auction.acceleratedRound ? '  •  Accelerated round' : ''}',
                style: const TextStyle(color: _gold, fontSize: 12, fontWeight: FontWeight.w600)),
          ),
          Text('${c.lotsLeft} to go', style: const TextStyle(color: _muted, fontSize: 12)),
        ]),
        const SizedBox(height: 8),
        Text(p.name, key: const Key('player-name'), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Wrap(spacing: 8, runSpacing: 6, children: [
          _Chip(roleLabel(roleOf(p))),
          _Chip(p.country, highlight: p.isOverseas),
          if (bat != null) _Chip(bat.hand == 'LHB' ? 'Left-hand bat' : 'Right-hand bat'),
          if (bowl != null) _Chip(pretty(bowl.style)),
          _Chip(p.iplMatches == 0 ? 'No IPL games yet' : '${p.iplMatches} IPL games'),
        ]),
        const SizedBox(height: 14),
        if (bat != null) _Rating('Batting', bat.score, pretty(bat.dna)),
        if (bowl != null) _Rating('Bowling', bowl.score, pretty(bowl.dna)),
        const SizedBox(height: 8),
        Row(children: [
          _Stat('Base price', formatLakh(lot.baseLakh)),
          if (p.mlPriceCr != null) _Stat('Model price', '${p.mlPriceCr!.toStringAsFixed(2)} Cr'),
        ]),
      ]),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, {this.highlight = false});
  final String text;
  final bool highlight;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: highlight ? _gold.withValues(alpha: 0.15) : _line,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text, style: TextStyle(fontSize: 12, color: highlight ? _gold : Colors.white)),
      );
}

class _Rating extends StatelessWidget {
  const _Rating(this.label, this.score, this.dna);
  final String label;
  final int score;
  final String dna;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          SizedBox(width: 64, child: Text(label, style: const TextStyle(color: _muted, fontSize: 12))),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: score / 100, minHeight: 8, color: _gold, backgroundColor: _line),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(width: 28, child: Text('$score', style: const TextStyle(fontWeight: FontWeight.w700))),
          SizedBox(width: 120, child: Text(dna, style: const TextStyle(color: _muted, fontSize: 12), overflow: TextOverflow.ellipsis)),
        ]),
      );
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: _muted, fontSize: 11)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );
}

class _BidPanel extends StatelessWidget {
  const _BidPanel({required this.c});
  final AuctionView c;

  @override
  Widget build(BuildContext context) {
    if (c.phase == AuctionPhase.result) return _ResultBanner(e: c.lastResult!);
    final a = c.auction;
    final leader = a.leader;
    final block = c.humanBlock;
    final mineLeading = leader == c.human;
    return _Panel(
      child: Column(children: [
        Row(children: [
          SizedBox(
            width: 64,
            height: 64,
            child: Stack(alignment: Alignment.center, children: [
              CircularProgressIndicator(
                value: (c.timeLeft / c.clockFull).clamp(0.0, 1.0),
                strokeWidth: 5,
                color: c.timeLeft < 3 ? _unsold : _gold,
                backgroundColor: _line,
              ),
              Text(c.timeLeft.clamp(0, 99).ceil().toString(),
                  key: const Key('countdown'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ]),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(leader == null ? 'Opening bid' : 'Current bid', style: const TextStyle(color: _muted, fontSize: 12)),
              Text(leader == null ? formatLakh(a.current!.baseLakh) : formatLakh(a.bidLakh),
                  key: const Key('current-bid'), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900)),
              if (leader != null)
                Row(children: [
                  _Badge(franchise(leader.id), size: 20),
                  const SizedBox(width: 6),
                  Text(mineLeading ? 'You lead' : '${leader.name} lead',
                      style: TextStyle(color: mineLeading ? _sold : Colors.white)),
                ]),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            flex: 3,
            child: FilledButton(
              key: const Key('bid'),
              style: FilledButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: Colors.black,
                disabledBackgroundColor: _line,
                padding: const EdgeInsets.symmetric(vertical: 18),
              ),
              onPressed: block == null ? c.humanBid : null,
              child: Text(block == null ? 'BID ${formatLakh(a.askLakh)}' : blockText(block),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: OutlinedButton(
              key: const Key('pass'),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 18)),
              onPressed: mineLeading ? null : c.humanPass,
              child: const Text('PASS'),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _ResultBanner extends StatelessWidget {
  const _ResultBanner({required this.e});
  final AuctionEvent e;

  @override
  Widget build(BuildContext context) {
    final sold = e.status == LotStatus.sold;
    return Container(
      key: const Key('result'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: (sold ? _sold : _unsold).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: sold ? _sold : _unsold),
      ),
      child: Row(children: [
        if (sold) _Badge(franchise(e.team!.id), size: 48),
        if (sold) const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(sold ? 'SOLD' : 'UNSOLD',
                style: TextStyle(color: sold ? _sold : _unsold, fontWeight: FontWeight.w900, fontSize: 22, letterSpacing: 2)),
            Text(sold ? 'to ${e.team!.name} for ${formatLakh(e.priceLakh)}' : 'No bids for ${e.lot.player.name}',
                style: const TextStyle(fontSize: 16)),
          ]),
        ),
      ]),
    );
  }
}

class _Feed extends StatelessWidget {
  const _Feed({required this.c});
  final AuctionView c;

  @override
  Widget build(BuildContext context) {
    final recentSales = c.recentResults.take(4).toList();
    return _Panel(
      title: 'Bids on this player',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (c.feed.isEmpty) const Text('No bids yet', style: TextStyle(color: _muted)),
        for (final b in c.feed.take(6))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              _Badge(franchise(b.teamId), size: 22),
              const SizedBox(width: 8),
              Expanded(child: Text(b.teamId == c.humanId ? 'You' : franchise(b.teamId).name)),
              Text(formatLakh(b.lakh), style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          ),
        if (recentSales.isNotEmpty) ...[
          const Divider(color: _line, height: 24),
          const Text('Last results', style: TextStyle(color: _muted, fontSize: 12)),
          const SizedBox(height: 6),
          for (final e in recentSales)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                e.status == LotStatus.sold
                    ? '${e.lot.player.name} → ${e.team!.id.toUpperCase()} ${formatLakh(e.priceLakh)}'
                    : '${e.lot.player.name} unsold',
                style: TextStyle(fontSize: 13, color: e.status == LotStatus.sold ? Colors.white : _muted),
              ),
            ),
        ],
      ]),
    );
  }
}

class _Teams extends StatelessWidget {
  const _Teams({required this.c});
  final AuctionView c;

  @override
  Widget build(BuildContext context) {
    final teams = [...c.auction.teams]..sort((a, b) => b.purseLakh.compareTo(a.purseLakh));
    return _Panel(
      title: 'Purses',
      child: Column(children: [
        for (final t in teams)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              _Badge(franchise(t.id), size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(t.id == c.humanId ? '${t.name} (you)' : t.name,
                    style: TextStyle(fontWeight: t.id == c.humanId ? FontWeight.w800 : FontWeight.w400)),
              ),
              Text('${t.squad.length}p  ', style: const TextStyle(color: _muted, fontSize: 12)),
              SizedBox(width: 72, child: Text(formatLakh(t.purseLakh), textAlign: TextAlign.right)),
            ]),
          ),
      ]),
    );
  }
}

class _MySquad extends StatelessWidget {
  const _MySquad({required this.c});
  final AuctionView c;

  @override
  Widget build(BuildContext context) {
    final me = c.human;
    return _Panel(
      title: 'My squad (${me.squad.length})',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final r in Role.values)
            _Chip('${roleLabel(r)}s ${me.count(r)}/${roleTargets[r]!.$2}', highlight: me.count(r) < roleTargets[r]!.$2),
        ]),
        const SizedBox(height: 10),
        if (me.squad.isEmpty) const Text('Nobody yet', style: TextStyle(color: _muted)),
        for (final p in me.squad)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              Expanded(child: Text('${p.player.name}${p.player.isOverseas ? '  ✈' : ''}')),
              Text(formatLakh(p.priceLakh), style: const TextStyle(color: _muted)),
            ]),
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// End of auction
// ---------------------------------------------------------------------------

class AuctionSummary extends StatelessWidget {
  const AuctionSummary({
    super.key,
    required this.c,
    required this.onRestart,
    this.onSetLineup,
    this.onOpenLeague,
  });
  final AuctionView c;
  final VoidCallback onRestart;
  final VoidCallback? onSetLineup;
  final VoidCallback? onOpenLeague;

  @override
  Widget build(BuildContext context) {
    final teams = [c.human, ...c.auction.teams.where((t) => t.id != c.humanId)];
    final rules = c.auction.rules;
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('AUCTION COMPLETE', style: TextStyle(color: _gold, letterSpacing: 3, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Text(
        c.human.squad.length >= rules.minSquad
            ? 'Your squad is ready'
            : 'You have ${c.human.squad.length} players — a squad needs ${rules.minSquad}',
        key: const Key('summary-title'),
        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 16),
      if (onOpenLeague != null)
        FilledButton(onPressed: onOpenLeague, child: const Text('Open offline league')),
      if (onSetLineup != null) ...[
        FilledButton(onPressed: onSetLineup, child: const Text('Set Playing XI')),
        const SizedBox(height: 16),
      ],
      for (final t in teams) ...[
        Material(
          color: _card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: _line)),
          clipBehavior: Clip.antiAlias,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              initiallyExpanded: t.id == c.humanId,
              tilePadding: const EdgeInsets.symmetric(horizontal: 16),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              leading: _Badge(franchise(t.id)),
              title: Text(t.id == c.humanId ? '${t.name} (you)' : t.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${t.squad.length} players  •  ${t.overseas} overseas  •  ${formatLakh(t.purseLakh)} left',
                  style: const TextStyle(color: _muted)),
              children: [
                for (final p in [...t.squad]..sort((a, b) => b.priceLakh.compareTo(a.priceLakh)))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(children: [
                      Expanded(child: Text('${p.player.name}${p.player.isOverseas ? '  ✈' : ''}')),
                      Text(roleLabel(roleOf(p.player)), style: const TextStyle(color: _muted, fontSize: 12)),
                      SizedBox(width: 80, child: Text(formatLakh(p.priceLakh), textAlign: TextAlign.right)),
                    ]),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
      ],
      OutlinedButton(onPressed: onRestart, child: const Text('Start a new auction')),
    ]);
  }
}
