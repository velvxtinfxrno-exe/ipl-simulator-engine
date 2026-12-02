/// The Oracle: the V3.3 pre-match scanner that works out a team's TSR
/// (Team Power Score) on each of the four pitches.
library;

import 'bowling_plan.dart';
import 'environment.dart';
import 'match.dart';
import 'player.dart';
import 'rules.dart';

class TsrLine {
  const TsrLine(this.label, this.points);
  final String label;
  final double points;
}

class TsrReport {
  TsrReport(this.pitch, this.batting, this.bowling, this.adjustments, this.wrongSpot);

  final Pitch pitch;
  final double batting; // top 7, wrong-spot penalty applied
  final double bowling; // power per over x overs, from the plan
  final List<TsrLine> adjustments; // bonuses (+) and penalties (-)
  final List<String> wrongSpot; // names batting out of position in the top 7

  double get total => batting + bowling + adjustments.fold<double>(0, (s, a) => s + a.points);
}

/// Batting power of the top 7 on [pitch], losing 20% for anyone out of position.
(double, List<String>) battingPower(List<Cricketer> order, Pitch pitch) {
  var sum = 0.0;
  final wrong = <String>[];
  for (var i = 0; i < 7 && i < order.length; i++) {
    final b = order[i].batting;
    if (b == null) continue;
    var power = b.pitch[pitch]!;
    if (!b.positions.contains(i + 1)) {
      power *= V33.wrongSpotFactor;
      wrong.add(order[i].name);
    }
    sum += power;
  }
  return (sum, wrong);
}

/// The 20 overs on [pitch]: from the squad's plan, or the engine's automatic choice.
List<Cricketer> plannedBowlers(Squad squad, Pitch pitch) {
  final ids = squad.plan?.forPitch(pitch);
  if (ids != null) return [for (final id in ids) squad.byId(id)];
  final attack = [...squad.players]..sort((a, b) => b.bowlingOn(pitch).compareTo(a.bowlingOn(pitch)));
  return [for (var i = 0; i < t20Overs; i++) attack[i % maxBowlers]];
}

TsrReport scan(Squad squad, Pitch pitch) {
  final (batting, wrong) = battingPower(squad.players, pitch);
  final overs = plannedBowlers(squad, pitch);
  final bowling = overs.fold<double>(0, (s, p) => s + (p.bowling?.perOver[pitch] ?? 0));

  final bat = Chemistry.batting(squad.players);
  final attack = AttackChemistry.of(overs);
  final lines = <TsrLine>[
    if (bat.leftRightMix) const TsrLine('Left/right mix in the top 5', V33.tsrLeftRight),
    if (bat.deepGuard) const TsrLine('Deep Guard at #8', V33.tsrDeepGuard),
    if (attack.diverse) const TsrLine('Attack diversity', V33.tsrDiversity),
    if (bat.anchorOverload) const TsrLine('Anchor overload', V33.tsrAnchorOverload),
    if (attack.copycat) const TsrLine('Copycat bowlers', V33.tsrCopycat),
    if (!attack.hasStar) const TsrLine('No star bowler', V33.tsrNoStar),
  ];
  return TsrReport(pitch, batting, bowling, lines, wrong);
}

/// TSR on all four pitches.
Map<Pitch, TsrReport> scanAll(Squad squad) => {for (final p in Pitch.values) p: scan(squad, p)};
