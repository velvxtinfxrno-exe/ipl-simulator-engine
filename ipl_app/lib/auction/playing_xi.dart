import '../engine/engine.dart';

const playingXiOverseasLimit = 4;

List<Cricketer> suggestXI(Iterable<Cricketer> roster) {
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
    if (player.isOverseas && overseas == playingXiOverseasLimit) continue;
    selected.add(player);
    if (player.isOverseas) overseas++;
    if (selected.length == t20Overs ~/ t20Quota) break;
  }
  for (final player in batting) {
    if (player.isOverseas && overseas == playingXiOverseasLimit) continue;
    if (selected.add(player) && player.isOverseas) overseas++;
    if (selected.length == squadSize) break;
  }
  return batting.where(selected.contains).toList();
}

List<String> suggestOvers(List<Cricketer> xi, Pitch pitch) {
  final attack = [...xi]
    ..sort((a, b) => b.bowlingOn(pitch).compareTo(a.bowlingOn(pitch)));
  final bowlers = attack.take(t20Overs ~/ t20Quota).toList();
  return List.generate(t20Overs, (i) => bowlers[i % bowlers.length].id);
}
