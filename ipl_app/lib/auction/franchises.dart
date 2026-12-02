/// The ten teams in the room. Names and colours live only here, so they can be
/// swapped for original names before the game is ever sold.
library;

import 'dart:ui' show Color;

class Franchise {
  const Franchise(this.id, this.short, this.name, this.color);
  final String id;
  final String short;
  final String name;
  final Color color;
}

const List<Franchise> franchises = [
  Franchise('csk', 'CSK', 'Chennai', Color(0xFFF9CD05)),
  Franchise('mi', 'MI', 'Mumbai', Color(0xFF1B6FD1)),
  Franchise('rcb', 'RCB', 'Bengaluru', Color(0xFFD1202F)),
  Franchise('kkr', 'KKR', 'Kolkata', Color(0xFF6A3FA0)),
  Franchise('srh', 'SRH', 'Hyderabad', Color(0xFFF26522)),
  Franchise('rr', 'RR', 'Rajasthan', Color(0xFFEA1A85)),
  Franchise('dc', 'DC', 'Delhi', Color(0xFF2E5CB8)),
  Franchise('pbks', 'PBKS', 'Punjab', Color(0xFFDD1F2D)),
  Franchise('gt', 'GT', 'Gujarat', Color(0xFF4A6FA5)),
  Franchise('lsg', 'LSG', 'Lucknow', Color(0xFF00A0DC)),
];

Franchise franchise(String id) => franchises.firstWhere((f) => f.id == id);
