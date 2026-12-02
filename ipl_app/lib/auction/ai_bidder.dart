/// Computer-controlled teams. Each has a personality and builds a balanced squad:
/// it pays more for roles it still needs and stops chasing roles it has filled.
library;

import 'dart:math';

import '../engine/player.dart';
import 'auction.dart';
import 'valuation.dart';

enum Style {
  aggressive('Aggressive', 1.15),
  balanced('Balanced', 1.0),
  thrifty('Thrifty', 0.88);

  const Style(this.label, this.factor);
  final String label;
  final double factor;
}

/// [chosen] How many of each role a 25-man squad aims for, and the minimum for 18.
const Map<Role, (int, int)> roleTargets = {
  Role.batter: (9, 6),
  Role.allRounder: (5, 3),
  Role.pace: (7, 5),
  Role.spin: (4, 2),
};

const int reservePerNeedLakh = 60;

class AiBidder {
  /// [mood] can be shared between bidders built for the same team, so a team's
  /// feeling about a player stays fixed while the room state is rebuilt.
  AiBidder(this.team, this.style, this.value, Random rng, {Map<String, double>? mood})
      : _rng = rng,
        _mood = mood ?? {};

  final AuctionTeam team;
  final Style style;
  final Map<String, double> value; // lakh, from Valuation.forRoom
  final Random _rng;
  final Map<String, double> _mood; // per-player noise, fixed for the whole lot

  /// The most this team will pay for [lot]'s player right now, in lakh.
  int limitFor(Auction a, Lot lot) {
    final p = lot.player;
    final mood = _mood.putIfAbsent(p.id, () => 0.9 + 0.2 * _rng.nextDouble());
    final need = needFor(a, p);
    if (need == 0) return 0;
    var v = value[p.id]! * style.factor * mood * need;

    // Overseas slots are scarce: hold some back early in the auction.
    if (p.isOverseas) {
      final left = a.rules.maxOverseas - team.overseas;
      if (left <= 0) return 0;
      if (left <= 2 && team.squad.length < a.rules.minSquad - 4) v *= 0.8;
    }

    // Pace spending: keep enough for the rest of the squad.
    final slotsLeft = max(1, a.rules.maxSquad - team.squad.length);
    final perSlot = team.purseLakh / slotsLeft;
    if (v > perSlot * 4 && team.squad.length > 4) v = max(perSlot * 4, lot.baseLakh.toDouble());

    // A player who fills a missing minimum is worth at least twice the base price.
    if (rolesFilled(p).any((r) => team.count(r) < roleTargets[r]!.$2)) v = max(v, lot.baseLakh * 2.0);

    // Late in the auction, a team short of 18 will take anyone at a fair price.
    if (team.squad.length < a.rules.minSquad && a.queue.length < 3 * (a.rules.minSquad - team.squad.length)) {
      v = max(v, lot.baseLakh * 1.5);
    }
    // [chosen] Keep about 60 lakh for every role minimum still to fill after this player.
    final fills = rolesFilled(p).where((r) => team.count(r) < roleTargets[r]!.$2).length;
    final reserve = max(0, unmetMinimums - fills) * reservePerNeedLakh;
    return min(v.round(), min(a.maxBidFor(team), team.purseLakh - reserve));
  }

  /// Roles still below their minimum, counted in players.
  int get unmetMinimums => roleTargets.entries
      .fold(0, (s, e) => s + max(0, e.value.$2 - team.count(e.key)));

  /// [chosen] More for roles the squad lacks, less for roles already filled. Once
  /// the open slots are only just enough for the missing roles, nothing else is bought.
  double needFactor(Auction a, Role role) {
    final (target, minimum) = roleTargets[role]!;
    final have = team.count(role);
    final slotsLeft = a.rules.maxSquad - team.squad.length;
    if (have < minimum) return 1.4;
    if (unmetMinimums >= slotsLeft) return 0;
    if (have < target) return 1.0;
    if (have < target + 2) return 0.55;
    return 0.25;
  }

  /// The strongest need this player meets for the team.
  double needFor(Auction a, Cricketer p) =>
      rolesFilled(p).map((r) => needFactor(a, r)).reduce(max);

  bool wantsToBid(Auction a) {
    final lot = a.current;
    if (lot == null || !a.canBid(team)) return false;
    return a.askLakh <= limitFor(a, lot);
  }
}

/// Runs bidding among AI teams until nobody raises, then hammers. Returns the event.
/// Each round one willing team (chosen at random, as in a real room) raises the bid.
AuctionEvent runLotWithAi(Auction a, List<AiBidder> bidders, Random rng) {
  while (true) {
    final willing = bidders.where((b) => b.wantsToBid(a)).toList();
    if (willing.isEmpty) return a.hammer();
    a.bid(willing[rng.nextInt(willing.length)].team);
  }
}

/// A whole auction with only AI teams (used for tests and for filling AI squads).
void runAiAuction(Auction a, List<AiBidder> bidders, Random rng) {
  while (a.nextLot() != null) {
    runLotWithAi(a, bidders, rng);
  }
}
