/// Mega-auction rules. All money is in lakh (100 lakh = 1 crore).
library;

import '../engine/player.dart';

class AuctionRules {
  const AuctionRules({
    this.purseLakh = 12000,
    this.minSquad = 18,
    this.maxSquad = 25,
    this.maxOverseas = 8,
    this.overseasCapLakh = 1800,
    this.minBaseLakh = 30,
  });

  /// [real] Each team starts a mega auction with Rs 120 crore.
  final int purseLakh;

  /// [real] A squad needs 18 to 25 players, at most 8 of them overseas.
  final int minSquad, maxSquad, maxOverseas;

  /// [real, IPL 2025-26] An overseas player cannot be bought for more than Rs 18 crore.
  final int overseasCapLakh;

  /// [real] The lowest base price.
  final int minBaseLakh;

  /// The next bid after [current] lakh.
  /// [real] +5 lakh up to Rs 1 crore. [chosen, commonly reported] +10 lakh to Rs 2 crore,
  /// +20 lakh to Rs 5 crore, then +25 lakh.
  int nextBid(int current) {
    if (current < 100) return current + 5;
    if (current < 200) return current + 10;
    if (current < 500) return current + 20;
    return current + 25;
  }

  /// Base price: the official 2026 base where the player was in that auction.
  /// [chosen] Otherwise (mostly retained players) from the model's price:
  /// 8+ crore -> 2 crore, 5+ -> 1.5 crore, 3+ -> 1 crore, IPL experience -> 75 lakh, else 30 lakh.
  int basePrice(Cricketer p) {
    final official = p.auction2026?.baseLakh;
    if (official != null) return official;
    final ml = p.mlPriceCr ?? 0;
    if (ml >= 8) return 200;
    if (ml >= 5) return 150;
    if (ml >= 3) return 100;
    if (p.iplMatches > 0) return 75;
    return minBaseLakh;
  }
}

/// Money as people say it: "30 L", "1.5 Cr", "18 Cr".
String formatLakh(int lakh) {
  if (lakh < 100) return '$lakh L';
  final cr = lakh / 100;
  final text = cr == cr.roundToDouble() ? cr.toStringAsFixed(0) : cr.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '');
  return '$text Cr';
}
