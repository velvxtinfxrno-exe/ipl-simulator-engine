import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ipl_app/auction/auction_engine.dart';
import 'package:ipl_app/online/lobby.dart';
import 'package:ipl_app/online/online_auction.dart';
import 'package:ipl_app/online/room.dart';
import 'package:ipl_app/online/room_backend.dart';

import '../engine/helpers.dart';

final pool = {for (final p in allPlayers) p.id: p};

Future<(MemoryRooms, String)> newRoom([int seed = 1]) async {
  final host = MemoryRooms('host-uid');
  final code = await createRoom(host, 'host-uid', 'Asha', 'csk', allPlayers, rng: Random(seed));
  return (host, code);
}

void main() {
  group('room moves', () {
    test('a new room: host in their seat, every other seat AI, 542 players in order', () async {
      final (host, code) = await newRoom();
      final r = host.peek(code)!;
      expect(code, matches(RegExp(r'^[A-HJ-NP-Z2-9]{5}$')));
      expect(r.status, RoomStatus.lobby);
      expect(r.seats['csk']!.name, 'Asha');
      expect(r.seats.values.where((s) => s == null), hasLength(9));
      expect(r.order, hasLength(542));
      expect(r.setNames.first, 'Marquee');
      expect(r.teams.values.every((t) => t.purseLakh == 12000), isTrue);
    });

    test('joining: free seats only, can switch seats, not after the start', () async {
      final (host, code) = await newRoom();
      final guest = host.asPlayer('g1');
      await joinRoom(guest, code, 'g1', 'Ben', 'mi');
      expect(() => joinRoom(host.asPlayer('g2'), code, 'g2', 'Cy', 'mi'), throwsA(isA<RoomError>()));
      await joinRoom(guest, code, 'g1', 'Ben', 'rcb');
      final r = host.peek(code)!;
      expect(r.seats['mi'], isNull);
      expect(r.seats['rcb']!.uid, 'g1');
      expect(() => host.update(code, (x) => x.start('g1')), throwsA(isA<RoomError>()), reason: 'only the host starts');
      await host.update(code, (x) => x.start('host-uid'));
      expect(() => joinRoom(host.asPlayer('g3'), code, 'g3', 'Di', 'kkr'), throwsA(isA<RoomError>()));
    });

    test('two bids on the same version: only the first counts', () async {
      final (host, code) = await newRoom();
      await joinRoom(host.asPlayer('g1'), code, 'g1', 'Ben', 'mi');
      final started = await host.update(code, (x) => x.start('host-uid'));
      final v = started.version;
      await host.update(code, (x) => x.bid('csk', v, pool));
      expect(() => host.update(code, (x) => x.bid('mi', v, pool)), throwsA(isA<RoomError>()));
      final r = host.peek(code)!;
      expect((r.leader, r.bidLakh), ('csk', 200), reason: 'first marquee player, base 2 Cr');
    });

    test('a bid the rules forbid is refused (the room uses the offline rules)', () async {
      final (host, code) = await newRoom();
      final r = await host.update(code, (x) => x.start('host-uid'));
      await host.update(code, (x) => x.bid('csk', r.version, pool));
      final r2 = host.peek(code)!;
      expect(() => r2.bid('csk', r2.version, pool), throwsA(isA<RoomError>()), reason: 'already leading');
    });

    test('hammer, result and next player; unsold players get the accelerated round', () async {
      final (host, code) = await newRoom();
      var r = await host.update(code, (x) => x.start('host-uid'));
      final first = r.currentPlayerId;
      r = await host.update(code, (x) => x.bid('csk', x.version, pool));
      expect(() => r.hammer(r.version - 1), throwsA(isA<RoomError>()), reason: 'stale hammer');
      r = await host.update(code, (x) => x.hammer(x.version));
      expect(r.lastResult!.teamId, 'csk');
      expect(r.teams['csk']!.purseLakh, 12000 - 200);
      expect(r.teams['csk']!.squad.single.$1, first);
      r = await host.update(code, (x) => x.next());
      expect(r.currentPlayerId, isNot(first));
      r = await host.update(code, (x) => x.hammer(x.version)); // nobody bid
      expect(r.lastResult!.sold, isFalse);
      expect(r.unsold, [r.currentPlayerId]);
    });

    test('a room survives being saved and loaded', () async {
      final (host, code) = await newRoom();
      var r = await host.update(code, (x) => x.start('host-uid'));
      r = await host.update(code, (x) => x.bid('csk', x.version, pool));
      final back = Room.fromMap(r.toMap());
      expect(back.toMap(), r.toMap());
    });
  });

  group('playing online', () {
    Future<void> settle() => pumpEventQueue();

    test('host and guest see the same auction; the guest can bid and win', () async {
      final (hostRooms, code) = await newRoom(3);
      final guestRooms = hostRooms.asPlayer('g1');
      await joinRoom(guestRooms, code, 'g1', 'Ben', 'mi');
      final h = OnlineAuction(backend: hostRooms, uid: 'host-uid', code: code, pool: allPlayers, rng: Random(1));
      final g = OnlineAuction(backend: guestRooms, uid: 'g1', code: code, pool: allPlayers, rng: Random(2));
      await settle();
      expect(h.isHost, isTrue);
      expect(g.isHost, isFalse);
      await hostRooms.update(code, (x) => x.start('host-uid'));
      await settle();
      expect(g.lot!.player.id, h.lot!.player.id);
      expect(g.humanId, 'mi');

      g.humanBid();
      await settle();
      expect(h.auction.leader!.id, 'mi', reason: 'the host sees the guest bid');
      expect(g.feed.first.teamId, 'mi');

      // Let the clock run with the guest passing; the host's AI keeps bidding.
      g.humanPass();
      for (var i = 0; i < 400 && h.phase == AuctionPhase.bidding; i++) {
        h.advance(0.25);
        g.advance(0.25);
        await settle();
      }
      expect(h.phase, AuctionPhase.result);
      expect(g.lastResult!.lot.player.id, h.lastResult!.lot.player.id);
      expect(g.lastResult!.priceLakh, h.lastResult!.priceLakh);
      h.dispose();
      g.dispose();
    });

    test('a whole online auction runs to the end with every rule kept', () async {
      final (hostRooms, code) = await newRoom(5);
      final guestRooms = hostRooms.asPlayer('g1');
      await joinRoom(guestRooms, code, 'g1', 'Ben', 'rcb');
      final h = OnlineAuction(backend: hostRooms, uid: 'host-uid', code: code, pool: allPlayers, rng: Random(1));
      final g = OnlineAuction(backend: guestRooms, uid: 'g1', code: code, pool: allPlayers, rng: Random(2));
      await settle();
      await hostRooms.update(code, (x) => x.start('host-uid'));
      await settle();
      var guard = 0;
      while (h.phase != AuctionPhase.finished && guard++ < 60000) {
        // Both humans grab cheap players until they have 18.
        for (final p in [h, g]) {
          if (p.phase == AuctionPhase.bidding && p.humanBlock == null && p.human.squad.length < 18 &&
              p.auction.askLakh <= 60) {
            p.humanBid();
          }
        }
        h.advance(1.0);
        g.advance(1.0);
        await settle();
      }
      expect(h.phase, AuctionPhase.finished);
      expect(g.phase, AuctionPhase.finished);
      final r = hostRooms.peek(code)!;
      final sold = [for (final t in r.teams.values) ...t.squad.map((s) => s.$1)];
      expect(sold.toSet().length, sold.length, reason: 'nobody sold twice');
      for (final e in r.teams.entries) {
        final squad = e.value.squad;
        expect(squad.length, lessThanOrEqualTo(25), reason: e.key);
        expect(squad.where((s) => pool[s.$1]!.isOverseas).length, lessThanOrEqualTo(8));
        expect(e.value.purseLakh + squad.fold<int>(0, (s, x) => s + x.$2), 12000);
      }
      expect(r.teams['csk']!.squad.length, greaterThanOrEqualTo(18));
      expect(r.teams['rcb']!.squad.length, greaterThanOrEqualTo(18));
      h.dispose();
      g.dispose();
    }, timeout: const Timeout(Duration(minutes: 3)));
  });
}
