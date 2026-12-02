/// Runs a live auction for one human team against AI teams.
///
/// Time only moves when [advance] is called (the screen calls it ten times a
/// second), so tests can play a whole auction instantly and exactly.
library;

import 'dart:math';

import 'package:flutter/foundation.dart';

import '../engine/player.dart';
import 'ai_bidder.dart';
import 'auction.dart';
import 'auction_rules.dart';
import 'auction_view.dart';
import 'franchises.dart';
import 'valuation.dart';

export 'auction_view.dart';

class AuctionController extends ChangeNotifier implements AuctionView {
  AuctionController({
    required List<Cricketer> pool,
    required this.humanId,
    Random? rng,
    AuctionRules rules = const AuctionRules(),
  }) : rng = rng ?? Random() {
    final teams = [for (final f in franchises) AuctionTeam(f.id, f.name, rules.purseLakh)];
    value = Valuation.forRoom(pool, slots: teams.length * rules.maxSquad, totalPurseLakh: teams.length * rules.purseLakh);
    auction = Auction.mega(teams, pool, value, rules: rules, rng: this.rng);
    var i = 0;
    ai = [
      for (final t in teams)
        if (t.id != humanId) AiBidder(t, Style.values[i++ % Style.values.length], value, this.rng),
    ];
    _autopilot = AiBidder(human, Style.balanced, value, this.rng);
  }

  /// [chosen] Seconds on the clock for a new player, and after each bid.
  static const double lotSeconds = 10, afterBidSeconds = 6, resultSeconds = 2.2;

  @override
  final String humanId;
  final Random rng;
  late final Map<String, double> value;
  @override
  late final Auction auction;
  late final List<AiBidder> ai;
  late final AiBidder _autopilot;

  @override
  AuctionPhase phase = AuctionPhase.bidding;
  @override
  double timeLeft = 0;
  double? _aiDueIn;
  bool humanPassed = false;
  @override
  final List<BidEntry> feed = [];
  @override
  AuctionEvent? lastResult;
  double _resultLeft = 0;
  @override
  int lotNumber = 0;
  bool started = false;

  @override
  AuctionTeam get human => auction.team(humanId);
  @override
  double get clockFull => lotSeconds;
  @override
  List<AuctionEvent> get recentResults => auction.history.reversed.toList();
  @override
  String? get subtitle => null;
  @override
  bool get canFinishEarly => true;
  @override
  Lot? get lot => auction.current;
  @override
  int get lotsLeft => auction.queue.length;

  /// Why the human cannot bid now, or null if they can.
  @override
  BidBlock? get humanBlock => phase == AuctionPhase.bidding ? auction.blockFor(human) : BidBlock.notOpen;

  void start() {
    started = true;
    _openNext();
  }

  void _openNext() {
    final next = auction.nextLot();
    if (next == null) {
      phase = AuctionPhase.finished;
      notifyListeners();
      return;
    }
    lotNumber++;
    phase = AuctionPhase.bidding;
    timeLeft = lotSeconds;
    humanPassed = false;
    feed.clear();
    _scheduleAi();
    notifyListeners();
  }

  /// The human is out of this lot if they passed or can never bid on it.
  bool get _humanOut {
    if (humanPassed) return true;
    final b = auction.blockFor(human);
    return b == BidBlock.squadFull || b == BidBlock.overseasFull || b == BidBlock.notEnoughPurse || b == BidBlock.overseasCap;
  }

  void _scheduleAi() {
    final willing = ai.any((b) => b.wantsToBid(auction));
    // [chosen] AI teams answer after 0.6-2.0 seconds, like people thinking.
    _aiDueIn = willing ? 0.6 + 1.4 * rng.nextDouble() : null;
  }

  void advance(double seconds) {
    if (!started) return;
    switch (phase) {
      case AuctionPhase.bidding:
        if (_humanOut && auction.leader != human) {
          // Nothing for the human to do: the AI teams finish this player at once.
          while (true) {
            final willing = ai.where((b) => b.wantsToBid(auction)).toList();
            if (willing.isEmpty) break;
            final t = willing[rng.nextInt(willing.length)].team;
            auction.bid(t);
            feed.insert(0, BidEntry(t.id, auction.bidLakh));
          }
          _finishLot(auction.hammer());
          return;
        }
        timeLeft -= seconds;
        if (_aiDueIn != null) {
          _aiDueIn = _aiDueIn! - seconds;
          if (_aiDueIn! <= 0) _aiBid();
        }
        if (timeLeft <= 0) _finishLot(auction.hammer());
      case AuctionPhase.result:
        _resultLeft -= seconds;
        if (_resultLeft <= 0) _openNext();
      case AuctionPhase.finished:
        break;
    }
    notifyListeners();
  }

  void _aiBid() {
    final willing = ai.where((b) => b.wantsToBid(auction)).toList();
    if (willing.isEmpty) {
      _aiDueIn = null;
      return;
    }
    _placeBid(willing[rng.nextInt(willing.length)].team);
  }

  void _placeBid(AuctionTeam t) {
    auction.bid(t);
    feed.insert(0, BidEntry(t.id, auction.bidLakh));
    timeLeft = max(timeLeft, afterBidSeconds);
    _scheduleAi();
  }

  @override
  void humanBid() {
    if (phase != AuctionPhase.bidding || !auction.canBid(human)) return;
    humanPassed = false;
    _placeBid(human);
    notifyListeners();
  }

  @override
  void humanPass() {
    if (phase != AuctionPhase.bidding || auction.leader == human) return;
    humanPassed = true;
    notifyListeners();
  }

  void _finishLot(AuctionEvent e) {
    lastResult = e;
    phase = AuctionPhase.result;
    _resultLeft = resultSeconds;
    notifyListeners();
  }

  /// Plays every remaining player at once. With [autoFillMine], an AI picks for
  /// the human team too, so it still ends with a legal squad.
  @override
  void simulateRest({bool autoFillMine = true}) {
    if (!started) started = true;
    if (phase == AuctionPhase.bidding && auction.current != null) {
      runLotWithAi(auction, [...ai, if (autoFillMine) _autopilot], rng);
    }
    while (auction.nextLot() != null) {
      runLotWithAi(auction, [...ai, if (autoFillMine) _autopilot], rng);
    }
    lastResult = auction.history.isEmpty ? null : auction.history.last;
    phase = AuctionPhase.finished;
    notifyListeners();
  }
}
