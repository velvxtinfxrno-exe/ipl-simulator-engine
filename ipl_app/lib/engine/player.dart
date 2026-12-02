/// Players as stored in assets/data/players.json (built by tools/build_players.py
/// from the V3.3 rulebook tables).
library;

import 'environment.dart';

class BattingProfile {
  const BattingProfile({
    required this.role,
    required this.hand,
    required this.dna,
    required this.score,
    required this.tier,
    required this.pitch,
    required this.positions,
  });

  factory BattingProfile.fromJson(Map<String, dynamic> j) => BattingProfile(
        role: j['role'] as String,
        hand: j['hand'] as String,
        dna: j['dna'] as String,
        score: j['score'] as int,
        tier: j['tier'] as int,
        pitch: _pitchMap(j['pitch'] as Map<String, dynamic>),
        positions: [for (final p in j['positions'] as List) p as int],
      );

  final String role; // BAT, AR, BOWL, WK, WK-BAT
  final String hand; // RHB or LHB
  final String dna; // ANCHOR, BASHER, FINISHER, ...
  final int score; // 1-100
  final int tier;
  final Map<Pitch, double> pitch; // power on each pitch
  final List<int> positions; // batting positions this player is suited to
}

class BowlingProfile {
  const BowlingProfile({
    required this.style,
    required this.dna,
    required this.score,
    required this.tier,
    required this.perOver,
  });

  factory BowlingProfile.fromJson(Map<String, dynamic> j) => BowlingProfile(
        style: j['style'] as String,
        dna: j['dna'] as String,
        score: j['score'] as int,
        tier: j['tier'] as int,
        perOver: _pitchMap(j['per_over'] as Map<String, dynamic>),
      );

  final String style; // RIGHT_ARM_PACE, LEG_SPIN, ...
  final String dna; // DEATH_SPECIALIST, STRIKE_SPINNER, ...
  final int score; // 1-100
  final int tier;
  final Map<Pitch, double> perOver; // power per over on each pitch

  bool get isPace => style.endsWith('_PACE');
}

class AuctionInfo {
  const AuctionInfo({required this.country, required this.baseLakh});
  final String country;
  final int baseLakh;
}

class Cricketer {
  const Cricketer({
    required this.id,
    required this.name,
    this.batting,
    this.bowling,
    this.auction2026,
    this.country = 'India',
    this.iplMatches = 0,
    this.mlPriceCr,
  });

  factory Cricketer.fromJson(Map<String, dynamic> j) {
    final a = j['auction_2026'] as Map<String, dynamic>?;
    return Cricketer(
      id: j['id'] as String,
      name: j['name'] as String,
      batting: j['batting'] == null ? null : BattingProfile.fromJson(j['batting'] as Map<String, dynamic>),
      bowling: j['bowling'] == null ? null : BowlingProfile.fromJson(j['bowling'] as Map<String, dynamic>),
      auction2026: a == null ? null : AuctionInfo(country: a['country'] as String, baseLakh: a['base_lakh'] as int),
      country: j['country'] as String? ?? 'India',
      iplMatches: j['ipl_matches'] as int? ?? 0,
      mlPriceCr: (j['ml_price_cr'] as num?)?.toDouble(),
    );
  }

  /// Ratings used for players missing a profile: they can still bat at 11 or bowl a part-time over.
  static const int defaultBatting = 15;
  static const int defaultBowling = 10;

  final String id;
  final String name;
  final BattingProfile? batting;
  final BowlingProfile? bowling;
  final AuctionInfo? auction2026;

  /// Country from the auction list or ESPNcricinfo; anyone not from India is overseas.
  final String country;

  /// IPL games played (Cricsheet ball-by-ball data).
  final int iplMatches;

  /// Price from the IPL_Predictor model, in crore.
  final double? mlPriceCr;

  bool get isOverseas => country != 'India';

  /// Batting rating (1-100) on [pitch]: the batter's score scaled by how they
  /// fare on that pitch compared with a neutral one.
  int battingOn(Pitch pitch) {
    final b = batting;
    if (b == null) return defaultBatting;
    return _scaled(b.score, b.pitch[pitch]!, b.pitch[Pitch.neutral]!);
  }

  /// Bowling rating (1-100) on [pitch], scaled the same way from the per-over power.
  int bowlingOn(Pitch pitch) {
    final b = bowling;
    if (b == null) return defaultBowling;
    return _scaled(b.score, b.perOver[pitch]!, b.perOver[Pitch.neutral]!);
  }

  bool get bowlsPace => bowling?.isPace ?? true;

  @override
  String toString() => name;
}

int _scaled(int score, double onPitch, double neutral) {
  final value = neutral <= 0 ? score.toDouble() : score * onPitch / neutral;
  return value.round().clamp(1, 100);
}

Map<Pitch, double> _pitchMap(Map<String, dynamic> j) => {
      for (final p in Pitch.values) p: (j[p.name] as num).toDouble(),
    };
