/// Match setup: pitch types, outcome weights and overs validation.
///
/// Ported from the Cricket Simulation Engine (environment.py), with the rulebook's
/// four pitches. Weights are tuned so first innings average about 185, like the
/// modern IPL (owner's choice, 7 Nov 2026); see test/engine/v33_test.dart.
library;

const int minOvers = 1;
const int maxOvers = 50;

enum Outcome {
  dot('0', 0),
  one('1', 1),
  two('2', 2),
  three('3', 3),
  four('4', 4),
  six('6', 6),
  wicket('Wicket', 0),
  wide('Wide', 0),
  noBall('No Ball', 0);

  const Outcome(this.label, this.batRuns);
  final String label;
  final int batRuns;

  bool get isExtra => this == wide || this == noBall;
}

enum Pitch {
  neutral('Neutral', 'Balanced, some help for spin', [32, 34, 7, 0.5, 13, 7.5, 3.6, 3, 0.6]),
  flat('Flat', 'Batting friendly', [31, 34, 7, 0.5, 13.5, 8.2, 3.3, 3, 0.6]),
  pace('Pace', 'Pace friendly', [34, 33, 6.5, 0.5, 13, 6.8, 4.2, 3, 0.6]),
  spin('Spin', 'Spin friendly', [34, 35, 6.5, 0.5, 12, 7, 4.0, 3, 0.6]);

  const Pitch(this.label, this.description, this.weights);
  final String label;
  final String description;

  /// Base weights in the same order as [Outcome.values].
  final List<double> weights;

  static Pitch parse(String value) {
    final key = value.trim().toLowerCase();
    return Pitch.values.firstWhere(
      (p) => p.name == key,
      orElse: () => throw InvalidMatchSetting('Invalid pitch type.'),
    );
  }
}

class InvalidMatchSetting implements Exception {
  InvalidMatchSetting(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Boundary Value Analysis rule: overs must be a whole number from 1 to 50.
int validateOvers(Object? overs) {
  final int value;
  if (overs is int) {
    value = overs;
  } else if (overs is double) {
    if (!overs.isFinite) throw InvalidMatchSetting('Invalid input. Please enter a number.');
    if (overs != overs.roundToDouble()) {
      throw InvalidMatchSetting('Invalid input. Please enter a whole number.');
    }
    value = overs.toInt();
  } else if (overs is String && int.tryParse(overs.trim()) != null) {
    value = int.parse(overs.trim());
  } else {
    throw InvalidMatchSetting('Invalid input. Please enter a number.');
  }
  if (value < minOvers || value > maxOvers) {
    throw InvalidMatchSetting('Boundary limit exceeded. Enter between $minOvers and $maxOvers.');
  }
  return value;
}

class MatchEnvironment {
  MatchEnvironment(this.pitch, Object? overs) : overs = validateOvers(overs);

  final Pitch pitch;
  final int overs;

  String get matchType => switch (overs) { 20 => 'T20', 50 => 'One-Day', _ => '$overs-over' };

  /// A copy of this pitch's outcome weights.
  List<double> get weights => List.of(pitch.weights);
}
