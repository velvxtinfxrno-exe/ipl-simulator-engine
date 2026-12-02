/// Innings and match flow: strike rotation, bowler rotation, the end-of-innings
/// rules (all out, overs complete, target reached) and the V3.3 in-match rules.
///
/// Ported from the Cricket Simulation Engine (match.py).
library;

import 'bowling_plan.dart';
import 'environment.dart';
import 'player.dart';
import 'regression.dart';
import 'rules.dart';
import 'simulation.dart';

const int ballsPerOver = 6;
const int squadSize = 11;
const int maxBowlers = 5;

/// Most overs one bowler may bowl: a fifth of the innings (4 in T20, 10 in ODI).
int bowlerQuota(int overs) => (overs / maxBowlers).ceil().clamp(1, overs);

class InvalidSquad implements Exception {
  InvalidSquad(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A playing XI in batting order, with an optional V3.3 bowling plan.
class Squad {
  Squad(this.name, List<Cricketer> players, {this.plan}) : players = List.unmodifiable(players) {
    if (this.players.length != squadSize) {
      throw InvalidSquad('$name needs exactly $squadSize players.');
    }
    if (this.players.map((p) => p.id).toSet().length != squadSize) {
      throw InvalidSquad('$name has the same player twice.');
    }
    plan?.validate(this.players.map((p) => p.id).toSet());
  }

  final String name;
  final List<Cricketer> players;
  final BowlingPlan? plan;

  Cricketer byId(String id) => players.firstWhere((p) => p.id == id);
}

class BatterScore {
  int runs = 0, balls = 0, fours = 0, sixes = 0;
  bool out = false;
}

class BowlerFigures {
  int balls = 0, runs = 0, wickets = 0;
  String get overs => '${balls ~/ ballsPerOver}.${balls % ballsPerOver}';
}

class Delivery {
  const Delivery(this.over, this.ball, this.result, this.runsAfter, this.wicketsAfter);

  final int over; // 0-based over number
  final int ball; // legal balls already bowled in this over before this delivery
  final BallResult result;
  final int runsAfter; // team score straight after this delivery
  final int wicketsAfter;

  String get scoreAfter => '$runsAfter/$wicketsAfter';

  /// Scorecard notation, e.g. 16.2 for the 2nd ball of the 17th over.
  String get label => '$over.${result.isLegal ? ball + 1 : ball}';
}

class Innings {
  Innings(this.batting, this.bowling, this.env, this.engine,
      {this.target, Map<String, FormModifier>? form})
      : form = form ?? const {},
        _batChem = Chemistry.batting(batting.players),
        _planIds = env.overs == t20Overs ? bowling.plan?.forPitch(env.pitch) : null {
    _attackChem = _planIds == null
        ? null
        : AttackChemistry.of([for (final id in _planIds) bowling.byId(id)]);
  }

  final Squad batting;
  final Squad bowling;
  final MatchEnvironment env;
  final SimulationCore engine;
  final int? target;
  final Map<String, FormModifier> form;

  final Chemistry _batChem;
  final List<String>? _planIds;
  AttackChemistry? _attackChem; // from the plan, or from the bowlers used so far

  int runs = 0;
  int wickets = 0;
  int legalBalls = 0;
  final List<Delivery> deliveries = [];
  final Map<String, BatterScore> batters = {};
  final Map<String, BowlerFigures> bowlers = {};
  final List<int> wicketBalls = []; // legal-ball count when each wicket fell
  int? _vetoUntil; // Survival Veto active until this legal-ball count

  int striker = 0;
  int nonStriker = 1;
  int nextBatter = 2;
  final Map<String, int> oversBowled = {}; // player id -> overs started
  Cricketer? bowler;
  Cricketer? previousBowler;

  int get maxWickets => batting.players.length - 1;
  int get maxBalls => env.overs * ballsPerOver;
  String get oversText => '${legalBalls ~/ ballsPerOver}.${legalBalls % ballsPerOver}';
  bool get usesPlan => _planIds != null;
  bool get vetoActive => _vetoUntil != null && legalBalls < _vetoUntil!;

  bool get isComplete =>
      wickets >= maxWickets || legalBalls >= maxBalls || (target != null && runs >= target!);

  BatterScore scoreOf(Cricketer p) => batters.putIfAbsent(p.id, BatterScore.new);

  Delivery playBall() {
    if (isComplete) throw StateError('Innings is already complete.');
    if (bowler == null) _startOver();

    final over = legalBalls ~/ ballsPerOver;
    final ball = legalBalls % ballsPerOver;
    final batter = batting.players[striker];
    final result = engine.bowl(batter, bowler!, env.pitch, contextFor(striker));

    final bs = scoreOf(batter);
    final bf = bowlers.putIfAbsent(bowler!.id, BowlerFigures.new);
    runs += result.totalRuns;
    bf.runs += result.totalRuns;
    if (result.isLegal) {
      legalBalls++;
      bs.balls++;
      bf.balls++;
    }
    bs.runs += result.runs;
    if (result.outcome == Outcome.four) bs.fours++;
    if (result.outcome == Outcome.six) bs.sixes++;

    if (result.isWicket) {
      wickets++;
      bs.out = true;
      bf.wickets++;
      wicketBalls.add(legalBalls);
      _checkVeto();
      if (wickets < maxWickets) striker = nextBatter++;
    } else if (result.runs.isOdd) {
      _swapStrike();
    }

    final delivery = Delivery(over, ball, result, runs, wickets);
    deliveries.add(delivery);

    if (result.isLegal && legalBalls % ballsPerOver == 0) {
      _swapStrike();
      previousBowler = bowler;
      bowler = null;
    }
    return delivery;
  }

  /// The V3.3 adjustments for the batter at [index] in the order facing the next ball.
  BallContext contextFor(int index) {
    final batter = batting.players[index];
    final c = BallContext();
    final score = scoreOf(batter);

    // Out of position: 20% skill drop.
    final positions = batter.batting?.positions ?? const [];
    if (positions.isNotEmpty && !positions.contains(index + 1)) {
      c.batFactor *= V33.wrongSpotFactor;
      c.tags.add('wrong_spot');
    }

    // Form from the regression engine.
    final f = form[batter.id];
    if (f != null) {
      c.batFactor *= f.battingFactor;
      if (score.balls == 0) c.forcedWicketChance = f.goldenDuckChance;
      if (f.reasons.isNotEmpty) c.tags.addAll(f.reasons);
    }

    // Vulnerability window and Flow State.
    if (score.balls < V33.vulnerableBalls) {
      c.wicketFactor *= V33.vulnerableWicket;
      c.tags.add('vulnerable');
    } else if (score.balls >= V33.flowBalls) {
      c.batFactor *= V33.flowSkill;
      c.wicketFactor *= V33.flowWicket;
      c.tags.add('flow');
    }

    if (score.runs >= 90 && score.runs < 100) {
      c.wicketFactor *= V33.nervousWicket;
      c.tags.add('nervous_90s');
    }

    // Survival Veto (with an Anchor in) or collapse risk (without one).
    final anchorIn = [striker, nonStriker].any((i) => batting.players[i].batting?.dna == 'ANCHOR');
    if (vetoActive && anchorIn) {
      c.sixFactor *= V33.vetoSix;
      c.fourFactor *= V33.vetoFour;
      c.dotFactor *= V33.vetoDot;
      c.wicketFactor *= V33.vetoWicket;
      c.tags.add('veto');
    } else if (!anchorIn && _recentWickets(V33.collapseWindow) >= V33.collapseWickets) {
      c.wicketFactor *= V33.collapseWicket;
      c.tags.add('collapse');
    }

    // Scoreboard pressure in a chase.
    if (target != null) {
      final left = maxBalls - legalBalls;
      final needed = target! - runs;
      if (left > 0 && needed * ballsPerOver / left > V33.pressureRate) {
        final over = needed * ballsPerOver / left - V33.pressureRate;
        c.fourFactor *= V33.pressureFour;
        c.sixFactor *= V33.pressureSix;
        c.wicketFactor *= (1 + over * V33.pressureWicketPerRun).clamp(1.0, V33.pressureWicketMax);
        c.tags.add('pressure');
      }
    }

    // Team chemistry.
    _batChem.applyTo(c);
    (_attackChem ?? AttackChemistry.of(_bowlersSoFar())).applyTo(c);
    return c;
  }

  int _recentWickets(int window) => wicketBalls.where((b) => legalBalls - b < window).length;

  void _checkVeto() {
    final inPowerplay = wicketBalls.where((b) => b <= Phase.powerplay.end * ballsPerOver).length;
    if (_vetoUntil == null && legalBalls <= Phase.powerplay.end * ballsPerOver && inPowerplay >= V33.vetoWickets) {
      _vetoUntil = legalBalls + V33.vetoBalls;
    }
  }

  Iterable<Cricketer> _bowlersSoFar() => [
        for (final id in oversBowled.keys) bowling.byId(id),
        if (bowler != null && !oversBowled.containsKey(bowler!.id)) bowler!,
      ];

  List<Delivery> playOver() {
    final played = <Delivery>[];
    while (!isComplete) {
      played.add(playBall());
      if (bowler == null) break; // over finished
    }
    return played;
  }

  void playAll() {
    while (!isComplete) {
      playBall();
    }
  }

  void _swapStrike() {
    final s = striker;
    striker = nonStriker;
    nonStriker = s;
  }

  void _startOver() {
    final over = legalBalls ~/ ballsPerOver;
    final next = _planIds != null ? bowling.byId(_planIds[over]) : chooseBowler();
    bowler = next;
    oversBowled[next.id] = (oversBowled[next.id] ?? 0) + 1;
  }

  /// Without a plan: best available of the side's top five bowlers on this
  /// pitch, within quota and not twice in a row.
  Cricketer chooseBowler() {
    final quota = bowlerQuota(env.overs);
    final attack = [...bowling.players]
      ..sort((a, b) => b.bowlingOn(env.pitch).compareTo(a.bowlingOn(env.pitch)));
    int used(Cricketer p) => oversBowled[p.id] ?? 0;
    var eligible = attack
        .take(maxBowlers)
        .where((p) => p != previousBowler && used(p) < quota)
        .toList();
    if (eligible.isEmpty) {
      // Fall back to a part-timer rather than breaking the rules.
      eligible = attack.where((p) => p != previousBowler).toList();
    }
    eligible.sort((a, b) {
      final byOversLeft = (quota - used(b)).compareTo(quota - used(a));
      return byOversLeft != 0 ? byOversLeft : b.bowlingOn(env.pitch).compareTo(a.bowlingOn(env.pitch));
    });
    return eligible.first;
  }
}

class CricketMatch {
  /// [form] holds each player's regression modifier for this match, by player id.
  CricketMatch(Squad teamA, Squad teamB, this.env, [SimulationCore? engine, Map<String, FormModifier>? form])
      : engine = engine ?? SimulationCore(),
        form = form ?? const {} {
    first = Innings(teamA, teamB, env, this.engine, form: this.form);
  }

  final MatchEnvironment env;
  final SimulationCore engine;
  final Map<String, FormModifier> form;
  late final Innings first;
  Innings? second;

  Innings get current => second ?? first;
  bool get isComplete => second != null && second!.isComplete;

  Delivery playBall() {
    final d = current.playBall();
    _advance();
    return d;
  }

  List<Delivery> playOver() {
    final played = current.playOver();
    _advance();
    return played;
  }

  void playInnings() {
    current.playAll();
    _advance();
  }

  void playAll() {
    while (!isComplete) {
      playInnings();
    }
  }

  void _advance() {
    if (second == null && first.isComplete) {
      second = Innings(first.bowling, first.batting, env, engine, target: first.runs + 1, form: form);
    }
  }

  /// "X won by N wickets", "Y won by N runs", "Match tied", or null while in play.
  String? result() {
    if (!isComplete) return null;
    final chase = second!;
    final defend = first;
    if (chase.runs >= chase.target!) {
      return '${chase.batting.name} won by ${plural(chase.maxWickets - chase.wickets, 'wicket')}';
    }
    if (chase.runs == defend.runs) return 'Match tied';
    return '${defend.batting.name} won by ${plural(defend.runs - chase.runs, 'run')}';
  }
}

String plural(int count, String word) => '$count $word${count == 1 ? '' : 's'}';
