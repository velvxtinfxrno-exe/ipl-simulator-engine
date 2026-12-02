import 'dart:math';

import '../engine/engine.dart';
import 'auction.dart';
import 'playing_xi.dart';

enum PlayoffStage {
  qualifier1('Qualifier 1'),
  eliminator('Eliminator'),
  qualifier2('Qualifier 2'),
  finalMatch('Final');

  const PlayoffStage(this.label);
  final String label;
}

class LeagueFixture {
  const LeagueFixture(
    this.round,
    this.home,
    this.away,
    this.pitch, {
    this.stage,
  });

  final int round;
  final AuctionTeam home;
  final AuctionTeam away;
  final Pitch pitch;
  final PlayoffStage? stage;

  String get id => stage?.name ?? '$round:${home.id}:${away.id}';
  String get label => stage?.label ?? 'Round $round';

  bool includes(AuctionTeam team) => home == team || away == team;
  AuctionTeam opponentOf(AuctionTeam team) => home == team ? away : home;
}

class LeagueResult {
  LeagueResult(CricketMatch match, {this.winnerId, String? summary})
    : summary = summary ?? match.result()!,
      homeRuns = match.first.runs,
      awayRuns = match.second!.runs,
      homeBalls = _ballsForRate(match.first),
      awayBalls = _ballsForRate(match.second!),
      score =
          '${match.first.runs}/${match.first.wickets} vs '
          '${match.second!.runs}/${match.second!.wickets}';

  LeagueResult.fromJson(Map<String, dynamic> data)
    : summary = data['summary'] as String,
      score = data['score'] as String,
      homeRuns = data['homeRuns'] as int,
      awayRuns = data['awayRuns'] as int,
      homeBalls = data['homeBalls'] as int,
      awayBalls = data['awayBalls'] as int,
      winnerId = data['winnerId'] as String?;

  final String? winnerId;
  final String summary;
  final String score;
  final int homeRuns;
  final int awayRuns;
  final int homeBalls;
  final int awayBalls;

  Map<String, Object?> toJson() => {
    'summary': summary,
    'score': score,
    'homeRuns': homeRuns,
    'awayRuns': awayRuns,
    'homeBalls': homeBalls,
    'awayBalls': awayBalls,
    'winnerId': winnerId,
  };

  static int _ballsForRate(Innings innings) =>
      innings.wickets == innings.maxWickets
      ? innings.maxBalls
      : innings.legalBalls;
}

class LeagueStanding {
  LeagueStanding(this.team);

  final AuctionTeam team;
  int played = 0, won = 0, lost = 0, tied = 0;
  int _runsFor = 0, _runsAgainst = 0, _ballsFaced = 0, _ballsBowled = 0;

  int get points => 2 * won + tied;
  double get netRunRate =>
      _runRate(_runsFor, _ballsFaced) - _runRate(_runsAgainst, _ballsBowled);

  double _runRate(int runs, int balls) =>
      balls == 0 ? 0 : ballsPerOver * runs / balls;

  void _add(int scored, int conceded, int faced, int bowled) {
    played++;
    if (scored > conceded) {
      won++;
    } else if (scored < conceded) {
      lost++;
    } else {
      tied++;
    }
    _runsFor += scored;
    _runsAgainst += conceded;
    _ballsFaced += faced;
    _ballsBowled += bowled;
  }
}

class AuctionLeague {
  AuctionLeague(List<AuctionTeam> teams, this.human)
    : rounds = _schedule(teams),
      _squads = {for (final team in teams) team: _suggestSquad(team)} {
    if (!_squads.containsKey(human)) {
      throw ArgumentError('The player’s team must be in the league.');
    }
  }

  final AuctionTeam human;
  final List<List<LeagueFixture>> rounds;
  final Map<AuctionTeam, Squad> _squads;
  final _results = <LeagueFixture, LeagueResult>{};
  final _playoffs = <PlayoffStage, LeagueFixture>{};
  final _seeds = <LeagueFixture, int>{};
  final _inProgress = <LeagueFixture, CricketMatch>{};

  Iterable<LeagueFixture> get fixtures => rounds.expand((round) => round);
  LeagueFixture? get nextPlayerFixture => [...fixtures, ...playoffFixtures]
      .where(
        (fixture) => fixture.includes(human) && !_results.containsKey(fixture),
      )
      .firstOrNull;
  int? get nextAiRound => fixtures
      .where(
        (fixture) => !fixture.includes(human) && !_results.containsKey(fixture),
      )
      .firstOrNull
      ?.round;
  int get completed =>
      _results.keys.where((fixture) => fixture.stage == null).length;
  bool get playoffsReady => completed == fixtures.length && _squads.length >= 4;
  AuctionTeam? get champion => _winner(PlayoffStage.finalMatch);
  LeagueFixture? get nextAiPlayoff => playoffFixtures
      .where(
        (fixture) => !fixture.includes(human) && !_results.containsKey(fixture),
      )
      .firstOrNull;

  List<LeagueFixture> get playoffFixtures {
    if (!playoffsReady) return const [];
    if (_playoffs.isEmpty) {
      final seeds = standings.take(4).map((row) => row.team).toList();
      _addPlayoff(PlayoffStage.qualifier1, seeds[0], seeds[1]);
      _addPlayoff(PlayoffStage.eliminator, seeds[2], seeds[3]);
    }
    final finalist = _winner(PlayoffStage.qualifier1);
    final survivor = _winner(PlayoffStage.eliminator);
    if (finalist != null && survivor != null) {
      _addPlayoff(
        PlayoffStage.qualifier2,
        _playoffs[PlayoffStage.qualifier1]!.opponentOf(finalist),
        survivor,
      );
    }
    final challenger = _winner(PlayoffStage.qualifier2);
    if (finalist != null && challenger != null) {
      _addPlayoff(PlayoffStage.finalMatch, finalist, challenger);
    }
    return List.unmodifiable(_playoffs.values);
  }

  void _addPlayoff(PlayoffStage stage, AuctionTeam home, AuctionTeam away) {
    _playoffs.putIfAbsent(
      stage,
      () => LeagueFixture(
        rounds.length + 1 + stage.index,
        home,
        away,
        Pitch.neutral,
        stage: stage,
      ),
    );
  }

  AuctionTeam? _winner(PlayoffStage stage) {
    final fixture = _playoffs[stage];
    final id = _results[fixture]?.winnerId;
    if (fixture == null || id == null) return null;
    return id == fixture.home.id ? fixture.home : fixture.away;
  }

  LeagueResult? resultOf(LeagueFixture fixture) => _results[fixture];
  CricketMatch? matchInProgress(LeagueFixture fixture) => _inProgress[fixture];

  List<LeagueStanding> get standings {
    final rows = {for (final team in _squads.keys) team: LeagueStanding(team)};
    for (final entry in _results.entries) {
      final fixture = entry.key;
      if (fixture.stage != null) continue;
      final score = entry.value;
      rows[fixture.home]!._add(
        score.homeRuns,
        score.awayRuns,
        score.homeBalls,
        score.awayBalls,
      );
      rows[fixture.away]!._add(
        score.awayRuns,
        score.homeRuns,
        score.awayBalls,
        score.homeBalls,
      );
    }
    return rows.values.toList()..sort((a, b) {
      final points = b.points.compareTo(a.points);
      if (points != 0) return points;
      final rate = b.netRunRate.compareTo(a.netRunRate);
      return rate != 0 ? rate : a.team.name.compareTo(b.team.name);
    });
  }

  CricketMatch startPlayerMatch(LeagueFixture fixture, Squad xi) {
    if (fixture != nextPlayerFixture) {
      throw StateError('Only the next league fixture can be started.');
    }
    final roster = human.squad.map((purchase) => purchase.player).toSet();
    if (xi.name != human.name ||
        !xi.players.every(roster.contains) ||
        xi.players.where((player) => player.isOverseas).length >
            playingXiOverseasLimit) {
      throw InvalidSquad('Choose an eligible XI from your auction squad.');
    }
    return _inProgress.putIfAbsent(fixture, () {
      final seed = Random().nextInt(1 << 30);
      _seeds[fixture] = seed;
      return _makeMatch(fixture, xi, SimulationCore(Random(seed)));
    });
  }

  void completePlayerMatch(LeagueFixture fixture, CricketMatch match) {
    if (_results.containsKey(fixture)) return;
    if (_inProgress[fixture] != match || !match.isComplete) {
      throw StateError('The fixture must finish before it can be recorded.');
    }
    _record(fixture, match);
    _inProgress.remove(fixture);
    _seeds.remove(fixture);
  }

  void simulateNextAiRound() {
    final round = nextAiRound;
    if (round == null) return;
    for (final fixture in rounds[round - 1]) {
      if (fixture.includes(human) || _results.containsKey(fixture)) continue;
      final match = _makeMatch(fixture)..playAll();
      _record(fixture, match);
    }
  }

  void simulateNextAiPlayoff() {
    final fixture = nextAiPlayoff;
    if (fixture != null) _record(fixture, _makeMatch(fixture)..playAll());
  }

  void _record(LeagueFixture fixture, CricketMatch match) {
    final difference = match.first.runs.compareTo(match.second!.runs);
    final winningTeam = difference > 0
        ? fixture.home
        : difference < 0
        ? fixture.away
        : null;
    if (winningTeam == null && fixture.stage != null) {
      final (winner, summary) = _playSuperOvers(fixture, match);
      _results[fixture] = LeagueResult(
        match,
        winnerId: winner.id,
        summary: summary,
      );
      return;
    }
    _results[fixture] = LeagueResult(match, winnerId: winningTeam?.id);
  }

  (AuctionTeam, String) _playSuperOvers(
    LeagueFixture fixture,
    CricketMatch match,
  ) {
    final home = match.first.batting;
    final away = match.first.bowling;
    final env = MatchEnvironment(fixture.pitch, 1);
    // The chasing side bats first in the first Super Over, then the order alternates.
    for (var attempt = 1; attempt <= 5; attempt++) {
      final awayFirst = attempt.isOdd;
      final batting = awayFirst ? away : home;
      final chasing = awayFirst ? home : away;
      final first = Innings(batting, chasing, env, match.engine);
      _playSuperOver(first);
      final second = Innings(
        chasing,
        batting,
        env,
        match.engine,
        target: first.runs + 1,
      );
      _playSuperOver(second);
      if (first.runs == second.runs) continue;
      final winner = (first.runs > second.runs) == awayFirst
          ? fixture.away
          : fixture.home;
      final score =
          '${first.batting.name} ${first.runs}/${first.wickets}, '
          '${second.batting.name} ${second.runs}/${second.wickets}';
      return (winner, '${winner.name} wins Super Over $attempt ($score)');
    }
    final seed = standings.firstWhere((row) => fixture.includes(row.team)).team;
    return (
      seed,
      '${seed.name} wins on league seeding after five tied Super Overs',
    );
  }

  void _playSuperOver(Innings innings) {
    while (!innings.isComplete && innings.wickets < 2) {
      innings.playBall();
    }
  }

  Map<String, Object?> toJson() => {
    'version': 1,
    'human': human.id,
    'teams': [
      for (final team in _squads.keys)
        {
          'id': team.id,
          'name': team.name,
          'purse': team.purseLakh,
          'squad': {for (final p in team.squad) p.player.id: p.priceLakh},
        },
    ],
    'results': {
      for (final entry in _results.entries) entry.key.id: entry.value.toJson(),
    },
    'active': {
      for (final entry in _inProgress.entries)
        entry.key.id: _saveMatch(entry.key, entry.value),
    },
  };

  Map<String, Object?> _saveMatch(LeagueFixture fixture, CricketMatch match) {
    final xi = fixture.home == human
        ? match.first.batting
        : match.first.bowling;
    final plan = xi.plan;
    return {
      'seed': _seeds[fixture],
      'balls':
          match.first.deliveries.length +
          (match.second?.deliveries.length ?? 0),
      'xi': [for (final player in xi.players) player.id],
      if (plan != null)
        'plan': {
          for (final pitch in Pitch.values) pitch.name: plan.forPitch(pitch),
        },
    };
  }

  factory AuctionLeague.fromJson(
    Map<String, dynamic> data,
    List<Cricketer> pool,
  ) {
    if (data['version'] != 1) {
      throw const FormatException('Unknown season version.');
    }
    final players = {for (final player in pool) player.id: player};
    final teams = [
      for (final team in (data['teams'] as List).cast<Map<String, dynamic>>())
        AuctionTeam(
            team['id'] as String,
            team['name'] as String,
            team['purse'] as int,
          )
          ..squad.addAll([
            for (final entry in (team['squad'] as Map<String, dynamic>).entries)
              Purchase(players[entry.key]!, entry.value as int),
          ]),
    ];
    final league = AuctionLeague(
      teams,
      teams.firstWhere((team) => team.id == data['human']),
    );
    LeagueFixture fixtureById(String id) => [
      ...league.fixtures,
      ...league.playoffFixtures,
    ].firstWhere((fixture) => fixture.id == id);
    for (final entry in (data['results'] as Map<String, dynamic>).entries) {
      league._results[fixtureById(entry.key)] = LeagueResult.fromJson(
        entry.value as Map<String, dynamic>,
      );
    }
    for (final entry in (data['active'] as Map<String, dynamic>).entries) {
      final fixture = fixtureById(entry.key);
      final saved = entry.value as Map<String, dynamic>;
      final plan = saved['plan'] as Map<String, dynamic>?;
      final xi = Squad(
        league.human.name,
        [for (final id in saved['xi'] as List) players[id]!],
        plan: plan == null
            ? null
            : BowlingPlan({
                for (final pitch in Pitch.values)
                  pitch: (plan[pitch.name] as List).cast<String>(),
              }),
      );
      final seed = saved['seed'] as int;
      final match = league._makeMatch(
        fixture,
        xi,
        SimulationCore(Random(seed)),
      );
      for (var i = 0; i < (saved['balls'] as int); i++) {
        match.playBall();
      }
      league._seeds[fixture] = seed;
      league._inProgress[fixture] = match;
    }
    return league;
  }

  CricketMatch _makeMatch(
    LeagueFixture fixture, [
    Squad? playerXI,
    SimulationCore? engine,
  ]) => CricketMatch(
    fixture.home == human ? playerXI! : _squads[fixture.home]!,
    fixture.away == human ? playerXI! : _squads[fixture.away]!,
    MatchEnvironment(fixture.pitch, t20Overs),
    engine,
  );

  static Squad _suggestSquad(AuctionTeam team) {
    final xi = suggestXI(team.squad.map((purchase) => purchase.player));
    if (xi.length != squadSize) {
      throw InvalidSquad(
        '${team.name} cannot field an eligible Playing XI. Finish an auction with enough players for every team.',
      );
    }
    return Squad(
      team.name,
      xi,
      plan: BowlingPlan({
        for (final pitch in Pitch.values) pitch: suggestOvers(xi, pitch),
      }),
    );
  }

  static List<List<LeagueFixture>> _schedule(List<AuctionTeam> teams) {
    if (teams.length < 2 ||
        teams.length.isOdd ||
        teams.map((team) => team.id).toSet().length != teams.length) {
      throw ArgumentError('The league needs an even number of distinct teams.');
    }
    final rotation = [...teams];
    final rounds = <List<LeagueFixture>>[];
    for (var round = 0; round < teams.length - 1; round++) {
      final fixtures = <LeagueFixture>[];
      for (var i = 0; i < teams.length ~/ 2; i++) {
        final first = rotation[i];
        final second = rotation[rotation.length - 1 - i];
        final swap = round.isOdd;
        fixtures.add(
          LeagueFixture(
            round + 1,
            swap ? second : first,
            swap ? first : second,
            Pitch.values[(round + i) % Pitch.values.length],
          ),
        );
      }
      rounds.add(List.unmodifiable(fixtures));
      rotation.insert(1, rotation.removeLast());
    }
    return List.unmodifiable(rounds);
  }
}
