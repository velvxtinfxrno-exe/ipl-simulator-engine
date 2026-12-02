/// One player's view of an online room.
///
/// Everyone watches the room document. The host's copy is also the auctioneer:
/// it runs the clock, bids for the AI teams in empty seats, drops the hammer
/// and brings up the next player. Like the offline controller, time only moves
/// in [advance], so tests can run several players through a room exactly.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../auction/ai_bidder.dart';
import '../auction/auction.dart';
import '../auction/auction_rules.dart';
import '../auction/auction_view.dart';
import '../auction/franchises.dart';
import '../auction/valuation.dart';
import '../engine/player.dart';
import 'room.dart';
import 'room_backend.dart';

class OnlineAuction extends ChangeNotifier implements AuctionView {
  OnlineAuction({
    required this.backend,
    required this.uid,
    required this.code,
    required List<Cricketer> pool,
    Random? rng,
  })  : pool = {for (final p in pool) p.id: p},
        rng = rng ?? Random() {
    value = Valuation.forRoom(pool, slots: 250, totalPurseLakh: 10 * const AuctionRules().purseLakh);
    _sub = backend.watch(code).listen(_onRoom);
  }

  final RoomBackend backend;
  final String uid;
  final String code;
  final Map<String, Cricketer> pool;
  final Random rng;
  late final Map<String, double> value;
  late final StreamSubscription<Room?> _sub;
  final Map<String, Map<String, double>> _moods = {}; // per AI team, kept across updates

  Room? room;
  Auction? _auction;
  String? error;

  double _remaining = 0; // seconds left on the clock for the current version
  int _seenVersion = -1;
  double? _aiDueIn;
  bool _writing = false;
  bool _passed = false;
  @override
  final List<BidEntry> feed = [];
  final List<AuctionEvent> _results = [];
  int _lastBid = 0;
  String? _lastLeader;

  bool get isHost => room?.hostUid == uid;
  bool get loaded => room != null;

  // ---- AuctionView ---------------------------------------------------------

  @override
  Auction get auction => _auction!;
  @override
  String get humanId => room!.teamOf(uid)!;
  @override
  AuctionTeam get human => auction.team(humanId);
  @override
  Lot? get lot => auction.current;
  @override
  AuctionPhase get phase => switch (room!.status) {
        RoomStatus.finished => AuctionPhase.finished,
        _ => room!.phase == LotPhase.bidding ? AuctionPhase.bidding : AuctionPhase.result,
      };
  @override
  double get timeLeft => max(0, _remaining);
  @override
  double get clockFull => Room.lotMs / 1000;
  @override
  AuctionEvent? get lastResult => _results.isEmpty ? null : _results.first;
  @override
  List<AuctionEvent> get recentResults => _results;
  @override
  int get lotNumber => room!.accelerated ? room!.order.length + room!.position + 1 : room!.position + 1;
  @override
  int get lotsLeft => room!.lotsLeft;
  @override
  BidBlock? get humanBlock => phase == AuctionPhase.bidding ? auction.blockFor(human) : BidBlock.notOpen;
  @override
  String? get subtitle => 'Room $code';
  @override
  bool get canFinishEarly => false;
  @override
  void simulateRest() {}

  // ---- room updates ----------------------------------------------------------

  void _onRoom(Room? r) {
    if (r == null) {
      error = 'Room $code no longer exists.';
      notifyListeners();
      return;
    }
    final before = room;
    room = r;
    _auction = r.toAuction(pool);

    if (r.version != _seenVersion) {
      _seenVersion = r.version;
      _remaining = (r.phase == LotPhase.bidding ? r.clockMs : Room.resultMs) / 1000;
      final newPlayer = before == null || before.currentPlayerId != r.currentPlayerId || before.accelerated != r.accelerated;
      if (newPlayer && r.phase == LotPhase.bidding) {
        feed.clear();
        _passed = false;
        _lastBid = 0;
        _lastLeader = null;
      }
      if (r.phase == LotPhase.bidding && r.leader != null && (r.bidLakh != _lastBid || r.leader != _lastLeader)) {
        feed.insert(0, BidEntry(r.leader!, r.bidLakh));
        _lastBid = r.bidLakh;
        _lastLeader = r.leader;
      }
      if (r.phase == LotPhase.result && before?.phase == LotPhase.bidding && r.lastResult != null) {
        final res = r.lastResult!;
        final p = pool[res.playerId]!;
        _results.insert(
          0,
          AuctionEvent(Lot(p, before!.setOfCurrent(), auction.rules.basePrice(p)),
              res.sold ? LotStatus.sold : LotStatus.unsold, res.sold ? auction.team(res.teamId!) : null, res.priceLakh),
        );
      }
      if (isHost) _scheduleAi();
    }
    notifyListeners();
  }

  /// Moves time on by [seconds]. Only the host acts; everyone's clock counts down.
  void advance(double seconds) {
    final r = room;
    if (r == null || r.status != RoomStatus.live) return;
    _remaining -= seconds;
    if (isHost && !_writing) {
      if (r.phase == LotPhase.bidding) {
        if (_aiDueIn != null) {
          _aiDueIn = _aiDueIn! - seconds;
          if (_aiDueIn! <= 0) _aiBid(r);
        }
        if (_remaining <= 0 && !_writing) _write((x) => x.hammer(r.version));
      } else if (_remaining <= 0) {
        _write((x) => x.next());
      }
    }
    notifyListeners();
  }

  List<AiBidder> _aiBidders() {
    var i = 0;
    return [
      for (final f in franchises)
        if (room!.seats[f.id] == null)
          AiBidder(auction.team(f.id), Style.values[i++ % Style.values.length], value, rng,
              mood: _moods.putIfAbsent(f.id, () => {})),
    ];
  }

  void _scheduleAi() {
    final r = room!;
    if (r.status != RoomStatus.live || r.phase != LotPhase.bidding) {
      _aiDueIn = null;
      return;
    }
    // [chosen] AI teams answer after 0.6-2.0 seconds, like the offline game.
    _aiDueIn = _aiBidders().any((b) => b.wantsToBid(auction)) ? 0.6 + 1.4 * rng.nextDouble() : null;
  }

  void _aiBid(Room r) {
    final willing = _aiBidders().where((b) => b.wantsToBid(auction)).toList();
    if (willing.isEmpty) {
      _aiDueIn = null;
      return;
    }
    final team = willing[rng.nextInt(willing.length)].team.id;
    final left = (_remaining * 1000).round();
    _write((x) => x.bid(team, r.version, pool, remainingMs: left));
  }

  Future<void> _write(Room Function(Room) change) async {
    _writing = true;
    try {
      await backend.update(code, change);
    } on RoomError {
      // Someone else moved first; the next room update brings us up to date.
    } finally {
      _writing = false;
    }
  }

  // ---- the player's buttons ------------------------------------------------

  @override
  void humanBid() {
    final r = room;
    if (r == null || humanBlock != null) return;
    _passed = false;
    final team = humanId;
    final left = (_remaining * 1000).round();
    backend.update(code, (x) => x.bid(team, r.version, pool, remainingMs: left)).catchError((Object e) {
      error = e is RoomError ? e.message : '$e';
      notifyListeners();
      return r;
    });
  }

  /// Online, passing just marks that you are out; the clock runs on for the others.
  @override
  void humanPass() {
    _passed = true;
    notifyListeners();
  }

  bool get passed => _passed;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
