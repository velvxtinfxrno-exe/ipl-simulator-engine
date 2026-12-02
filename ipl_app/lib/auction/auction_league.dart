import '../engine/engine.dart';
import 'auction.dart';
import 'playing_xi.dart';

class LeagueFixture {
  const LeagueFixture(this.round, this.home, this.away, this.pitch);

  final int round;
  final AuctionTeam home;
  final AuctionTeam away;
  final Pitch pitch;

  bool includes(AuctionTeam team) => home == team || away == team;
  AuctionTeam opponentOf(AuctionTeam team) => home == team ? away : home;
}

class LeagueResult {
  LeagueResult(CricketMatch match)
    : summary = match.result()!,
      homeRuns = match.first.runs,
      awayRuns = match.second!.runs,
      homeBalls = _ballsForRate(match.first),
      awayBalls = _ballsForRate(match.second!),
      score =
          '${match.first.runs}/${match.first.wickets} vs '
          '${match.second!.runs}/${match.second!.wickets}';

  final String summary;
  final String score;
  final int homeRuns;
  final int awayRuns;
  final int homeBalls;
  final int awayBalls;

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
  final _inProgress = <LeagueFixture, CricketMatch>{};

  Iterable<LeagueFixture> get fixtures => rounds.expand((round) => round);
  LeagueFixture? get nextPlayerFixture => fixtures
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
  int get completed => _results.length;
  LeagueResult? resultOf(LeagueFixture fixture) => _results[fixture];
  CricketMatch? matchInProgress(LeagueFixture fixture) => _inProgress[fixture];

  List<LeagueStanding> get standings {
    final rows = {for (final team in _squads.keys) team: LeagueStanding(team)};
    for (final entry in _results.entries) {
      final fixture = entry.key;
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
    return _inProgress.putIfAbsent(fixture, () => _makeMatch(fixture, xi));
  }

  void completePlayerMatch(LeagueFixture fixture, CricketMatch match) {
    if (_results.containsKey(fixture)) return;
    if (_inProgress[fixture] != match || !match.isComplete) {
      throw StateError('The fixture must finish before it can be recorded.');
    }
    _results[fixture] = LeagueResult(match);
    _inProgress.remove(fixture);
  }

  void simulateNextAiRound() {
    final round = nextAiRound;
    if (round == null) return;
    for (final fixture in rounds[round - 1]) {
      if (fixture.includes(human) || _results.containsKey(fixture)) continue;
      final match = _makeMatch(fixture)..playAll();
      _results[fixture] = LeagueResult(match);
    }
  }

  CricketMatch _makeMatch(LeagueFixture fixture, [Squad? playerXI]) =>
      CricketMatch(
        fixture.home == human ? playerXI! : _squads[fixture.home]!,
        fixture.away == human ? playerXI! : _squads[fixture.away]!,
        MatchEnvironment(fixture.pitch, t20Overs),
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
