/// What the live auction screen needs, so the same screen shows an offline
/// game ([AuctionController]) or an online room ([OnlineAuction]).
library;

import 'package:flutter/foundation.dart';

import 'auction.dart';

enum AuctionPhase { bidding, result, finished }

class BidEntry {
  const BidEntry(this.teamId, this.lakh);
  final String teamId;
  final int lakh;
}

abstract class AuctionView implements Listenable {
  Auction get auction;
  String get humanId;
  AuctionTeam get human;
  Lot? get lot;
  AuctionPhase get phase;
  double get timeLeft; // seconds
  double get clockFull; // seconds the clock started from
  List<BidEntry> get feed;
  AuctionEvent? get lastResult;
  List<AuctionEvent> get recentResults; // newest first
  int get lotNumber;
  int get lotsLeft;
  BidBlock? get humanBlock;

  /// Shown on the top bar, e.g. the room code.
  String? get subtitle;

  /// Offline only: finish at once with an AI picking for the human.
  bool get canFinishEarly;

  void humanBid();
  void humanPass();
  void simulateRest();
}
