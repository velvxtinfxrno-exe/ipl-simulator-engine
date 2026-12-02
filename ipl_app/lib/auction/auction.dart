/// The auction itself: players come up one at a time, teams raise the bid,
/// and the auctioneer's hammer sells the player or leaves them unsold.
///
/// The engine keeps no clock. The screen (or a test) runs the countdown and
/// calls [Auction.hammer] when time runs out, so the rules can be tested exactly.
library;

import 'dart:math';

import '../engine/player.dart';
import 'auction_rules.dart';
import 'valuation.dart';

class AuctionTeam {
  AuctionTeam(this.id, this.name, this.purseLakh);

  final String id;
  final String name;
  int purseLakh;
  final List<Purchase> squad = [];

  int get overseas => squad.where((p) => p.player.isOverseas).length;
  /// Players in the squad who cover need [r] (see [rolesFilled]).
  int count(Role r) => squad.where((p) => rolesFilled(p.player).contains(r)).length;
}

class Purchase {
  const Purchase(this.player, this.priceLakh);
  final Cricketer player;
  final int priceLakh;
}

class Lot {
  const Lot(this.player, this.set, this.baseLakh);
  final Cricketer player;
  final String set;
  final int baseLakh;
}

enum LotStatus { waiting, open, sold, unsold }

/// Why a team may not bid right now (null means it may).
enum BidBlock { notOpen, alreadyLeading, squadFull, overseasFull, overseasCap, notEnoughPurse }

class AuctionEvent {
  const AuctionEvent(this.lot, this.status, this.team, this.priceLakh);
  final Lot lot;
  final LotStatus status; // sold or unsold
  final AuctionTeam? team;
  final int priceLakh;
}

class Auction {
  Auction(this.teams, List<Lot> lots, {this.rules = const AuctionRules()}) : queue = List.of(lots) {
    if (teams.map((t) => t.id).toSet().length != teams.length) {
      throw ArgumentError('Team ids must be unique.');
    }
  }

  /// Sets in the order players come up: marquee first, then by role, with
  /// players who have never played in the IPL after those who have.
  factory Auction.mega(List<AuctionTeam> teams, List<Cricketer> pool, Map<String, double> value,
      {AuctionRules rules = const AuctionRules(), Random? rng}) {
    final r = rng ?? Random();
    final byValue = [...pool]..sort((a, b) => value[b.id]!.compareTo(value[a.id]!));
    final marquee = byValue.take(12).toList()..shuffle(r);
    final rest = byValue.skip(12).toList();
    const order = [Role.batter, Role.allRounder, Role.pace, Role.spin];
    const names = {
      Role.batter: 'Batters', Role.allRounder: 'All-rounders', Role.pace: 'Fast bowlers', Role.spin: 'Spinners',
    };
    final lots = [for (final p in marquee) Lot(p, 'Marquee', rules.basePrice(p))];
    for (final experienced in [true, false]) {
      for (final role in order) {
        final group = rest.where((p) => roleOf(p) == role && (p.iplMatches > 0) == experienced).toList();
        // Bigger names first within a set, like the real auction's set numbering.
        group.sort((a, b) => value[b.id]!.compareTo(value[a.id]!));
        for (var i = 0; i < group.length; i += 12) {
          final chunk = group.sublist(i, min(i + 12, group.length))..shuffle(r);
          final label = '${names[role]}${experienced ? '' : ' (new)'} ${i ~/ 12 + 1}';
          lots.addAll(chunk.map((p) => Lot(p, label, rules.basePrice(p))));
        }
      }
    }
    return Auction(teams, lots, rules: rules);
  }

  final AuctionRules rules;
  final List<AuctionTeam> teams;
  final List<Lot> queue;
  final List<Lot> unsold = [];
  final List<AuctionEvent> history = [];
  bool acceleratedRound = false;

  Lot? current;
  LotStatus status = LotStatus.waiting;
  int bidLakh = 0; // current highest bid (0 before the first bid)
  AuctionTeam? leader;

  bool get isFinished => current == null && queue.isEmpty && (acceleratedRound || unsold.isEmpty);

  AuctionTeam team(String id) => teams.firstWhere((t) => t.id == id);

  /// What a bid from anyone would be now: the base price first, then the next step.
  int get askLakh => leader == null ? current!.baseLakh : rules.nextBid(bidLakh);

  /// Brings up the next player. After the main list, unsold players get one
  /// accelerated round at their base price.
  Lot? nextLot() {
    if (current != null) throw StateError('Finish the current player first.');
    if (queue.isEmpty && !acceleratedRound && unsold.isNotEmpty) {
      acceleratedRound = true;
      queue.addAll(unsold);
      unsold.clear();
    }
    if (queue.isEmpty) return null;
    current = queue.removeAt(0);
    status = LotStatus.open;
    bidLakh = 0;
    leader = null;
    return current;
  }

  /// The most a team can bid and still fill its squad to the minimum at base price.
  int maxBidFor(AuctionTeam t) {
    final stillNeeded = max(0, rules.minSquad - t.squad.length - 1);
    var limit = t.purseLakh - stillNeeded * rules.minBaseLakh;
    if (current != null && current!.player.isOverseas) limit = min(limit, rules.overseasCapLakh);
    return limit;
  }

  BidBlock? blockFor(AuctionTeam t) {
    if (current == null || status != LotStatus.open) return BidBlock.notOpen;
    if (leader == t) return BidBlock.alreadyLeading;
    if (t.squad.length >= rules.maxSquad) return BidBlock.squadFull;
    final p = current!.player;
    if (p.isOverseas && t.overseas >= rules.maxOverseas) return BidBlock.overseasFull;
    if (p.isOverseas && askLakh > rules.overseasCapLakh) return BidBlock.overseasCap;
    if (askLakh > maxBidFor(t)) return BidBlock.notEnoughPurse;
    return null;
  }

  bool canBid(AuctionTeam t) => blockFor(t) == null;

  /// [t] raises the bid to [askLakh].
  void bid(AuctionTeam t) {
    final block = blockFor(t);
    if (block != null) throw StateError('${t.name} cannot bid: ${block.name}');
    bidLakh = askLakh;
    leader = t;
  }

  /// The hammer falls: sold to the leader, or unsold if nobody bid.
  AuctionEvent hammer() {
    final lot = current;
    if (lot == null) throw StateError('No player is up.');
    final AuctionEvent e;
    if (leader == null) {
      status = LotStatus.unsold;
      if (!acceleratedRound) unsold.add(lot);
      e = AuctionEvent(lot, LotStatus.unsold, null, 0);
    } else {
      status = LotStatus.sold;
      leader!.purseLakh -= bidLakh;
      leader!.squad.add(Purchase(lot.player, bidLakh));
      e = AuctionEvent(lot, LotStatus.sold, leader, bidLakh);
    }
    history.add(e);
    current = null;
    return e;
  }
}
