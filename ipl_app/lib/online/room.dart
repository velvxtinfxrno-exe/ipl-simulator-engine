/// An online auction room, stored as one Firestore document (rooms/{code}).
///
/// [Room] is plain data with pure operations: each returns a changed copy, or
/// throws [RoomError] when the move is not allowed. The backend runs them
/// inside a transaction, so two people pressing BID at once can never both win.
library;

import 'dart:math';

import '../auction/auction.dart';
import '../auction/auction_rules.dart';
import '../auction/franchises.dart';
import '../engine/player.dart';

class RoomError implements Exception {
  RoomError(this.message);
  final String message;
  @override
  String toString() => message;
}

enum RoomStatus { lobby, live, finished }

enum LotPhase { bidding, result }

class Seat {
  const Seat(this.uid, this.name);
  final String uid;
  final String name;
  Map<String, dynamic> toMap() => {'uid': uid, 'name': name};
  static Seat fromMap(Map<String, dynamic> m) => Seat(m['uid'] as String, m['name'] as String);
}

class TeamState {
  const TeamState(this.purseLakh, this.squad);
  final int purseLakh;
  final List<(String, int)> squad; // (player id, price in lakh)

  Map<String, dynamic> toMap() => {
        'purse': purseLakh,
        'squad': [for (final (id, price) in squad) {'id': id, 'price': price}],
      };
  static TeamState fromMap(Map<String, dynamic> m) => TeamState(
        m['purse'] as int,
        [for (final s in m['squad'] as List) ((s as Map)['id'] as String, s['price'] as int)],
      );
}

class LastResult {
  const LastResult(this.playerId, this.teamId, this.priceLakh);
  final String playerId;
  final String? teamId; // null when unsold
  final int priceLakh;
  bool get sold => teamId != null;
  Map<String, dynamic> toMap() => {'player': playerId, 'team': teamId, 'price': priceLakh};
  static LastResult fromMap(Map<String, dynamic> m) =>
      LastResult(m['player'] as String, m['team'] as String?, m['price'] as int);
}

class Room {
  const Room({
    required this.code,
    required this.hostUid,
    required this.status,
    required this.seats,
    required this.teams,
    required this.order,
    required this.setNames,
    this.position = -1,
    this.accelerated = false,
    this.unsold = const [],
    this.phase = LotPhase.bidding,
    this.bidLakh = 0,
    this.leader,
    this.version = 0,
    this.clockMs = 0,
    this.lastResult,
  });

  /// [chosen] Clock for a new player and after each bid, and how long a result shows.
  static const int lotMs = 10000, afterBidMs = 6000, resultMs = 2500;

  final String code;
  final String hostUid;
  final RoomStatus status;
  final Map<String, Seat?> seats; // franchise id -> human in that seat (null = AI)
  final Map<String, TeamState> teams;

  /// Lot order, fixed by the host at creation: (player id, index into [setNames]).
  final List<(String, int)> order;
  final List<String> setNames;

  final int position; // index into [order], or into [unsold] during the accelerated round
  final bool accelerated;
  final List<String> unsold; // player ids waiting for the accelerated round
  final LotPhase phase;
  final int bidLakh;
  final String? leader;
  final int version; // goes up on every bid and every new player, so stale moves are refused
  final int clockMs; // time left when this version was written
  final LastResult? lastResult;

  // ---- reading -------------------------------------------------------------

  String? get currentPlayerId {
    if (status != RoomStatus.live || position < 0) return null;
    if (accelerated) return position < unsold.length ? unsold[position] : null;
    return position < order.length ? order[position].$1 : null;
  }

  String setOfCurrent() =>
      accelerated ? 'Accelerated round' : (position >= 0 && position < order.length ? setNames[order[position].$2] : '');

  int get lotsLeft => accelerated ? unsold.length - position - 1 : order.length - position - 1 + unsold.length;

  String? teamOf(String uid) {
    for (final e in seats.entries) {
      if (e.value?.uid == uid) return e.key;
    }
    return null;
  }

  /// An [Auction] holding this room's state, so the offline rules decide every bid.
  Auction toAuction(Map<String, Cricketer> pool, {AuctionRules rules = const AuctionRules()}) {
    final ts = [
      for (final f in franchises)
        AuctionTeam(f.id, f.name, teams[f.id]!.purseLakh)
          ..squad.addAll([for (final (id, price) in teams[f.id]!.squad) Purchase(pool[id]!, price)]),
    ];
    final a = Auction(ts, const [], rules: rules)..acceleratedRound = accelerated;
    final id = currentPlayerId;
    if (id != null) {
      final p = pool[id]!;
      a.current = Lot(p, setOfCurrent(), rules.basePrice(p));
      a.status = phase == LotPhase.bidding ? LotStatus.open : LotStatus.sold;
      a.bidLakh = bidLakh;
      a.leader = leader == null ? null : a.team(leader!);
    }
    return a;
  }

  // ---- moves ---------------------------------------------------------------

  /// A new room in the lobby, with the host in [teamId] and every other seat AI.
  static Room create({
    required String code,
    required String hostUid,
    required String hostName,
    required String teamId,
    required List<Lot> lots,
    AuctionRules rules = const AuctionRules(),
  }) {
    final names = <String>[];
    final order = <(String, int)>[];
    for (final lot in lots) {
      var i = names.indexOf(lot.set);
      if (i < 0) {
        names.add(lot.set);
        i = names.length - 1;
      }
      order.add((lot.player.id, i));
    }
    return Room(
      code: code,
      hostUid: hostUid,
      status: RoomStatus.lobby,
      seats: {for (final f in franchises) f.id: f.id == teamId ? Seat(hostUid, hostName) : null},
      teams: {for (final f in franchises) f.id: TeamState(rules.purseLakh, const [])},
      order: order,
      setNames: names,
    );
  }

  Room join(String uid, String name, String teamId) {
    if (status != RoomStatus.lobby) throw RoomError('The auction has already started.');
    if (!seats.containsKey(teamId)) throw RoomError('No such team.');
    final mine = teamOf(uid);
    if (seats[teamId] != null && mine != teamId) throw RoomError('${franchise(teamId).name} is taken.');
    final s = Map.of(seats);
    if (mine != null) s[mine] = null; // switching seats
    s[teamId] = Seat(uid, name.trim().isEmpty ? 'Player' : name.trim());
    return _copy(seats: s);
  }

  Room leave(String uid) {
    final mine = teamOf(uid);
    if (mine == null || status != RoomStatus.lobby || uid == hostUid) return this;
    return _copy(seats: Map.of(seats)..[mine] = null);
  }

  Room start(String uid) {
    if (uid != hostUid) throw RoomError('Only the host can start.');
    if (status != RoomStatus.lobby) throw RoomError('Already started.');
    return _copy(status: RoomStatus.live, position: 0, phase: LotPhase.bidding, bidLakh: 0, clearLeader: true,
        version: version + 1, clockMs: lotMs);
  }

  /// [teamId] bids. [seenVersion] is the version the bidder was looking at, and
  /// [remainingMs] the clock the host had left, so the clock only ever goes up to [afterBidMs].
  Room bid(String teamId, int seenVersion, Map<String, Cricketer> pool, {int? remainingMs}) {
    if (status != RoomStatus.live || phase != LotPhase.bidding) throw RoomError('Bidding is closed.');
    if (seenVersion != version) throw RoomError('Someone bid first.');
    final a = toAuction(pool);
    final team = a.team(teamId);
    final block = a.blockFor(team);
    if (block != null) throw RoomError('Cannot bid: ${block.name}');
    a.bid(team);
    return _copy(bidLakh: a.bidLakh, leader: teamId, version: version + 1,
        clockMs: max(remainingMs ?? clockMs, afterBidMs));
  }

  /// The hammer: sold to the leader, or unsold. Only valid for the version that ran out.
  Room hammer(int seenVersion) {
    if (status != RoomStatus.live || phase != LotPhase.bidding) throw RoomError('Nothing to hammer.');
    if (seenVersion != version) throw RoomError('A bid came in.');
    final id = currentPlayerId!;
    if (leader == null) {
      return _copy(phase: LotPhase.result, lastResult: LastResult(id, null, 0), version: version + 1,
          unsold: accelerated ? unsold : [...unsold, id]);
    }
    final t = teams[leader]!;
    final newTeams = Map.of(teams)..[leader!] = TeamState(t.purseLakh - bidLakh, [...t.squad, (id, bidLakh)]);
    return _copy(phase: LotPhase.result, teams: newTeams, lastResult: LastResult(id, leader, bidLakh),
        version: version + 1);
  }

  /// After a result: the next player, the accelerated round, or the end.
  Room next() {
    if (status != RoomStatus.live || phase != LotPhase.result) throw RoomError('Not between players.');
    var pos = position + 1;
    var acc = accelerated;
    var waiting = unsold;
    if (!acc && pos >= order.length) {
      if (unsold.isEmpty) return _copy(status: RoomStatus.finished, version: version + 1);
      acc = true;
      pos = 0;
      waiting = [...unsold]; // the accelerated round goes through this list once
    } else if (acc && pos >= unsold.length) {
      return _copy(status: RoomStatus.finished, version: version + 1);
    }
    return _copy(position: pos, accelerated: acc, unsold: waiting, phase: LotPhase.bidding, bidLakh: 0,
        clearLeader: true, version: version + 1, clockMs: lotMs);
  }

  // ---- storage -------------------------------------------------------------

  Map<String, dynamic> toMap() => {
        'code': code,
        'host': hostUid,
        'status': status.name,
        'seats': {for (final e in seats.entries) e.key: e.value?.toMap()},
        'teams': {for (final e in teams.entries) e.key: e.value.toMap()},
        'order': [for (final (id, s) in order) '$id|$s'],
        'sets': setNames,
        'position': position,
        'accelerated': accelerated,
        'unsold': unsold,
        'phase': phase.name,
        'bid': bidLakh,
        'leader': leader,
        'version': version,
        'clockMs': clockMs,
        'last': lastResult?.toMap(),
      };

  static Room fromMap(Map<String, dynamic> m) => Room(
        code: m['code'] as String,
        hostUid: m['host'] as String,
        status: RoomStatus.values.byName(m['status'] as String),
        seats: {
          for (final e in (m['seats'] as Map).entries)
            e.key as String: e.value == null ? null : Seat.fromMap(Map<String, dynamic>.from(e.value as Map)),
        },
        teams: {
          for (final e in (m['teams'] as Map).entries)
            e.key as String: TeamState.fromMap(Map<String, dynamic>.from(e.value as Map)),
        },
        order: [
          for (final s in m['order'] as List)
            ((s as String).split('|')[0], int.parse(s.split('|')[1])),
        ],
        setNames: [for (final s in m['sets'] as List) s as String],
        position: m['position'] as int,
        accelerated: m['accelerated'] as bool,
        unsold: [for (final s in m['unsold'] as List) s as String],
        phase: LotPhase.values.byName(m['phase'] as String),
        bidLakh: m['bid'] as int,
        leader: m['leader'] as String?,
        version: m['version'] as int,
        clockMs: m['clockMs'] as int,
        lastResult: m['last'] == null ? null : LastResult.fromMap(Map<String, dynamic>.from(m['last'] as Map)),
      );

  Room _copy({
    RoomStatus? status,
    Map<String, Seat?>? seats,
    Map<String, TeamState>? teams,
    int? position,
    bool? accelerated,
    List<String>? unsold,
    LotPhase? phase,
    int? bidLakh,
    String? leader,
    bool clearLeader = false,
    int? version,
    int? clockMs,
    LastResult? lastResult,
  }) =>
      Room(
        code: code,
        hostUid: hostUid,
        status: status ?? this.status,
        seats: seats ?? this.seats,
        teams: teams ?? this.teams,
        order: order,
        setNames: setNames,
        position: position ?? this.position,
        accelerated: accelerated ?? this.accelerated,
        unsold: unsold ?? this.unsold,
        phase: phase ?? this.phase,
        bidLakh: bidLakh ?? this.bidLakh,
        leader: clearLeader ? null : (leader ?? this.leader),
        version: version ?? this.version,
        clockMs: clockMs ?? this.clockMs,
        lastResult: lastResult ?? this.lastResult,
      );
}

/// A 5-letter room code without look-alike letters (no I, O, 0, 1).
String newRoomCode(Random rng) {
  const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  return String.fromCharCodes([for (var i = 0; i < 5; i++) letters.codeUnitAt(rng.nextInt(letters.length))]);
}
