/// Loads the player database shipped with the app.
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'player.dart';

const String playersAsset = 'assets/data/players.json';

/// Parses the players.json text. Kept separate from asset loading so tests can use it.
List<Cricketer> parsePlayers(String json) => [
      for (final p in jsonDecode(json) as List) Cricketer.fromJson(p as Map<String, dynamic>),
    ];

Future<List<Cricketer>> loadPlayers() async => parsePlayers(await rootBundle.loadString(playersAsset));
