/// Creating and joining rooms.
library;

import 'dart:math';

import '../auction/auction.dart';
import '../auction/auction_rules.dart';
import '../auction/franchises.dart';
import '../auction/valuation.dart';
import '../engine/player.dart';
import 'room.dart';
import 'room_backend.dart';

/// Creates a room with the host in [teamId] and returns its code. The player
/// order is worked out here, once, and saved in the room for everyone.
Future<String> createRoom(RoomBackend backend, String uid, String name, String teamId, List<Cricketer> pool,
    {Random? rng}) async {
  final r = rng ?? Random();
  const rules = AuctionRules();
  final value = Valuation.forRoom(pool, slots: 250, totalPurseLakh: 10 * rules.purseLakh);
  final teams = [for (final f in franchises) AuctionTeam(f.id, f.name, rules.purseLakh)];
  final lots = Auction.mega(teams, pool, value, rng: r).queue;
  for (var attempt = 0; attempt < 5; attempt++) {
    final code = newRoomCode(r);
    try {
      await backend.create(Room.create(
          code: code, hostUid: uid, hostName: name, teamId: teamId, lots: lots));
      return code;
    } on RoomError {
      continue; // code already in use: pick another
    }
  }
  throw RoomError('Could not find a free room code.');
}

Future<Room> joinRoom(RoomBackend backend, String code, String uid, String name, String teamId) =>
    backend.update(code.trim().toUpperCase(), (r) => r.join(uid, name, teamId));
