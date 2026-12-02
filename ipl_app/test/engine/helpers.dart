import 'dart:io';

import 'package:ipl_app/engine/engine.dart';

/// All players from the real database (flutter test runs from the package folder).
final List<Cricketer> allPlayers = parsePlayers(File('assets/data/players.json').readAsStringSync());

Cricketer byName(String name) => allPlayers.firstWhere((p) => p.name == name);

Squad squad(String name, List<String> players) => Squad(name, [for (final n in players) byName(n)]);

/// Two realistic XIs in batting order.
Squad teamA() => squad('Blue', [
      'Rohit Sharma', 'Ishan Kishan', 'Suryakumar Yadav', 'Tilak Varma', 'Hardik Pandya',
      'Naman Dhir', 'Mitchell Santner', 'Deepak Chahar', 'Trent Boult', 'Jasprit Bumrah', 'Ashwani Kumar',
    ]);

Squad teamB() => squad('Red', [
      'Virat Kohli', 'Phil Salt', 'Rajat Patidar', 'Liam Livingstone', 'Jitesh Sharma',
      'Tim David', 'Krunal Pandya', 'Bhuvneshwar Kumar', 'Josh Hazlewood', 'Yash Dayal', 'Suyash Sharma',
    ]);

/// Eleven copies of one profile, for controlled experiments.
Squad uniform(String name, {int bat = 50, int bowl = 50, String style = 'RIGHT_ARM_PACE'}) => Squad(name, [
      for (var i = 0; i < 11; i++) fake('$name$i', bat: bat, bowl: bowl, style: style),
    ]);

Cricketer fake(String id, {int bat = 50, int bowl = 50, String style = 'RIGHT_ARM_PACE'}) => Cricketer(
      id: id,
      name: id,
      batting: BattingProfile(
        role: 'AR', hand: 'RHB', dna: 'FLOATER', score: bat, tier: 2,
        pitch: {for (final p in Pitch.values) p: 1.0}, positions: const [1, 2, 3, 4, 5, 6, 7],
      ),
      bowling: BowlingProfile(
        style: style, dna: 'CONTAINMENT', score: bowl, tier: 2,
        perOver: {for (final p in Pitch.values) p: 0.35},
      ),
    );
