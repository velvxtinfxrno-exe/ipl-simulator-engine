import 'package:flutter/material.dart';
import 'dart:math';
import 'ai_press_conference_screen.dart';

// -------------------------------------------------------------
// 🤖 INSTANT LIVE MATCH SIMULATOR - AI CAPTAIN EDITION (V3.5)
// -------------------------------------------------------------
class LiveMatchSimulatorScreen extends StatefulWidget {
  final String team1;
  final String team2;

  const LiveMatchSimulatorScreen({
    super.key, 
    this.team1 = "Mumbai Indians", 
    this.team2 = "Chennai Super Kings" // Using RCB mock data under the hood for now
  });

  @override
  State<LiveMatchSimulatorScreen> createState() => _LiveMatchSimulatorScreenState();
}

class _LiveMatchSimulatorScreenState extends State<LiveMatchSimulatorScreen> {
  bool isMatchPlayed = false;
  String selectedPitch = "Flat"; 

  Map<String, dynamic> innings1Data = {};
  Map<String, dynamic> innings2Data = {};
  String matchResultSummary = "";

  // 🧬 V3.5 Detailed Player Rosters (Includes DNA, Hand, and Stats for AI)
  final List<Map<String, dynamic>> team1Roster = [
    {'id': 'mi_p1', 'name': 'R. Sharma', 'role': 'BAT', 'dna': 'ANCHOR', 'hand': 'RHB', 'bat_flat': 85, 'bowl_flat': 50},
    {'id': 'mi_p2', 'name': 'I. Kishan', 'role': 'WK', 'dna': 'BASHER', 'hand': 'LHB', 'bat_flat': 82, 'bowl_flat': 50},
    {'id': 'mi_p3', 'name': 'S. Yadav', 'role': 'BAT', 'dna': 'ENFORCER', 'hand': 'RHB', 'bat_flat': 94, 'bowl_flat': 50},
    {'id': 'mi_p4', 'name': 'T. Varma', 'role': 'BAT', 'dna': 'STABILIZER', 'hand': 'LHB', 'bat_flat': 82, 'bowl_flat': 50},
    {'id': 'mi_p5', 'name': 'H. Pandya', 'role': 'AR', 'dna': 'FINISHER', 'hand': 'RHB', 'bat_flat': 84, 'bowl_flat': 78},
    {'id': 'mi_p6', 'name': 'T. David', 'role': 'BAT', 'dna': 'FINISHER', 'hand': 'RHB', 'bat_flat': 80, 'bowl_flat': 50},
    {'id': 'mi_p7', 'name': 'R. Shepherd', 'role': 'AR', 'dna': 'FINISHER', 'hand': 'RHB', 'bat_flat': 75, 'bowl_flat': 74},
    {'id': 'mi_p8', 'name': 'G. Coetzee', 'role': 'BOWL', 'dna': 'ENFORCER_PACE', 'hand': 'RHP', 'bat_flat': 60, 'bowl_flat': 80},
    {'id': 'mi_p9', 'name': 'P. Chawla', 'role': 'BOWL', 'dna': 'CONTAINMENT', 'hand': 'RHP', 'bat_flat': 55, 'bowl_flat': 78},
    {'id': 'mi_p10', 'name': 'J. Bumrah', 'role': 'BOWL', 'dna': 'DEATH_SPEC', 'hand': 'RHP', 'bat_flat': 50, 'bowl_flat': 94},
    {'id': 'mi_p11', 'name': 'A. Madhwal', 'role': 'BOWL', 'dna': 'DEATH_SPEC', 'hand': 'RHP', 'bat_flat': 50, 'bowl_flat': 76},
  ];

  final List<Map<String, dynamic>> team2Roster = [
    {'id': 'rcb_p1', 'name': 'V. Kohli', 'role': 'BAT', 'dna': 'ANCHOR', 'hand': 'RHB', 'bat_flat': 94, 'bowl_flat': 50},
    {'id': 'rcb_p2', 'name': 'F. du Plessis', 'role': 'BAT', 'dna': 'ANCHOR', 'hand': 'RHB', 'bat_flat': 84, 'bowl_flat': 50},
    {'id': 'rcb_p3', 'name': 'R. Patidar', 'role': 'BAT', 'dna': 'ENFORCER', 'hand': 'RHB', 'bat_flat': 82, 'bowl_flat': 50},
    {'id': 'rcb_p4', 'name': 'G. Maxwell', 'role': 'AR', 'dna': 'BASHER', 'hand': 'RHB', 'bat_flat': 86, 'bowl_flat': 76},
    {'id': 'rcb_p5', 'name': 'C. Green', 'role': 'AR', 'dna': 'ENFORCER', 'hand': 'RHB', 'bat_flat': 82, 'bowl_flat': 78},
    {'id': 'rcb_p6', 'name': 'D. Karthik', 'role': 'WK', 'dna': 'FINISHER', 'hand': 'RHB', 'bat_flat': 82, 'bowl_flat': 50},
    {'id': 'rcb_p7', 'name': 'M. Lomror', 'role': 'BAT', 'dna': 'ENFORCER', 'hand': 'LHB', 'bat_flat': 76, 'bowl_flat': 50},
    {'id': 'rcb_p8', 'name': 'K. Sharma', 'role': 'BOWL', 'dna': 'STRIKE_SPIN', 'hand': 'RHP', 'bat_flat': 55, 'bowl_flat': 76},
    {'id': 'rcb_p9', 'name': 'M. Siraj', 'role': 'BOWL', 'dna': 'NEW_BALL', 'hand': 'RHP', 'bat_flat': 50, 'bowl_flat': 82},
    {'id': 'rcb_p10', 'name': 'Y. Dayal', 'role': 'BOWL', 'dna': 'NEW_BALL', 'hand': 'LHP', 'bat_flat': 50, 'bowl_flat': 78},
    {'id': 'rcb_p11', 'name': 'L. Ferguson', 'role': 'BOWL', 'dna': 'ENFORCER_PACE', 'hand': 'RHP', 'bat_flat': 50, 'bowl_flat': 82},
  ];

  void _executeInstantSimulation() {
    innings1Data = _simulateInnings(
      battingTeam: widget.team1,
      bowlingTeam: widget.team2,
      battingRoster: team1Roster,
      bowlingRoster: team2Roster,
      targetToWin: null, 
    );

    int target = innings1Data['runs'] + 1;

    innings2Data = _simulateInnings(
      battingTeam: widget.team2,
      bowlingTeam: widget.team1,
      battingRoster: team2Roster,
      bowlingRoster: team1Roster,
      targetToWin: target,
    );

    if (innings2Data['runs'] >= target) {
      int wicketsLeft = 10 - (innings2Data['wickets'] as int);
      matchResultSummary = "${widget.team2.toUpperCase()} won by $wicketsLeft wickets!";
    } else if (innings2Data['runs'] < innings1Data['runs']) {
      int runsMargin = innings1Data['runs'] - (innings2Data['runs'] as int);
      matchResultSummary = "${widget.team1.toUpperCase()} won by $runsMargin runs!";
    } else {
      matchResultSummary = "Match Tied! (Super Over triggered)";
    }

    setState(() {
      isMatchPlayed = true;
    });
  }

  // 🧠 THE AI CAPTAIN: Dynamic Bowler Selection
  String _calculateAIBowlerSelection({
    required List<Map<String, dynamic>> availableBowlers,
    required Map<String, dynamic> activeBatter,
    required int currentOver,
    required Map<String, int> oversBowledTracker,
  }) {
    String bestBowlerId = '';
    double highestScore = -999.0;

    // Filter to only players who can bowl (Bowlers & All-Rounders)
    var eligibleBowlers = availableBowlers.where((b) => b['role'] == 'BOWL' || b['role'] == 'AR').toList();

    for (var bowler in eligibleBowlers) {
      String bowlerId = bowler['id'];
      int bowled = oversBowledTracker[bowlerId] ?? 0;
      
      // Quota check
      if (bowled >= 4) continue; 

      double score = double.tryParse(bowler['bowl_flat']?.toString() ?? '60') ?? 60.0;
      String bDna = bowler['dna'] ?? '';

      // Phase Alignment
      if (currentOver <= 6 && bDna == 'NEW_BALL') score += 15;
      if (currentOver >= 16 && bDna == 'DEATH_SPEC') score += 20;
      if (currentOver > 6 && currentOver < 16 && bDna == 'CONTAINMENT') score += 10;

      // Matchup Logic (LHB vs Spin)
      if (activeBatter['hand'] == 'LHB' && bDna == 'STRIKE_SPIN') score += 8; 

      // Anti-Basher suppression
      if (activeBatter['dna'] == 'BASHER' && bDna == 'CONTAINMENT') score += 12; 

      // Add a tiny random factor so the AI isn't 100% predictable
      score += Random().nextDouble() * 5;

      if (score > highestScore) {
        highestScore = score;
        bestBowlerId = bowlerId;
      }
    }
    
    // Fallback if everyone is bowled out (rare logic safety net)
    if (bestBowlerId == '') bestBowlerId = eligibleBowlers.first['id'];

    return bestBowlerId;
  }

  Map<String, dynamic> _simulateInnings({
    required String battingTeam,
    required String bowlingTeam,
    required List<Map<String, dynamic>> battingRoster,
    required List<Map<String, dynamic>> bowlingRoster,
    int? targetToWin,
  }) {
    int totalRuns = 0;
    int totalWickets = 0;
    int totalBalls = 0;
    List<String> logs = [];

    Map<String, Map<String, dynamic>> batterStats = {};
    for (var p in battingRoster) {
      batterStats[p['name']] = {'runs': 0, 'balls': 0, 'fours': 0, 'sixes': 0, 'dismissal': 'not out'};
    }
    
    Map<String, Map<String, dynamic>> bowlerStats = {};
    Map<String, int> oversBowledTracker = {}; // Tracks overs for the AI
    for (var p in bowlingRoster) {
      if (p['role'] == 'BOWL' || p['role'] == 'AR') {
        bowlerStats[p['name']] = {'balls': 0, 'runs': 0, 'wickets': 0};
        oversBowledTracker[p['id']] = 0;
      }
    }

    int currentStrikerIdx = 0;
    int currentNonStrikerIdx = 1;
    Random rng = Random();

    for (int over = 0; over < 20; over++) {
      // 🧠 AI Captain makes a decision
      String currentBowlerId = _calculateAIBowlerSelection(
        availableBowlers: bowlingRoster,
        activeBatter: battingRoster[currentStrikerIdx],
        currentOver: over + 1,
        oversBowledTracker: oversBowledTracker,
      );

      var currentBowlerMap = bowlingRoster.firstWhere((b) => b['id'] == currentBowlerId);
      String currentBowlerName = currentBowlerMap['name'];
      
      // Update AI Tracker
      oversBowledTracker[currentBowlerId] = (oversBowledTracker[currentBowlerId] ?? 0) + 1;
      
      logs.add("🤖 AI CAPTAIN: Brings in $currentBowlerName for Over ${over + 1}");

      for (int ball = 1; ball <= 6; ball++) {
        totalBalls++;
        var strikerMap = battingRoster[currentStrikerIdx];
        String strikerName = strikerMap['name'];
        
        batterStats[strikerName]!['balls']++;
        bowlerStats[currentBowlerName]!['balls']++;

        double wicketChance = 0.05; 
        double runWeight = rng.nextDouble();

        if (totalBalls <= 4) wicketChance += 0.03; 
        if (totalWickets >= 3 && over < 6) wicketChance += 0.04;
        if (selectedPitch == "Spin") wicketChance += 0.01;
        if (selectedPitch == "Seam" && over < 6) wicketChance += 0.02;

        String ballPrefix = "$over.$ball: $currentBowlerName to $strikerName,";

        if (rng.nextDouble() < wicketChance) {
          totalWickets++;
          bowlerStats[currentBowlerName]!['wickets']++;
          batterStats[strikerName]!['dismissal'] = 'b $currentBowlerName';
          
          logs.add("$ballPrefix OUT! Clean bowled or caught in deep!");
          
          if (totalWickets >= 10) break;
          currentStrikerIdx = max(currentStrikerIdx, currentNonStrikerIdx) + 1;
        } else {
          int ballRuns = 0;
          if (runWeight > 0.92) ballRuns = 6;
          else if (runWeight > 0.75) ballRuns = 4;
          else if (runWeight > 0.45) ballRuns = 1;
          else if (runWeight > 0.35) ballRuns = 2;

          totalRuns += ballRuns;
          batterStats[strikerName]!['runs'] += ballRuns;
          bowlerStats[currentBowlerName]!['runs'] += ballRuns;
          
          if (ballRuns == 4) batterStats[strikerName]!['fours']++;
          if (ballRuns == 6) batterStats[strikerName]!['sixes']++;

          if (ballRuns > 0) {
            logs.add("$ballPrefix $ballRuns run(s).");
          } else {
            logs.add("$ballPrefix dot ball.");
          }

          if (ballRuns % 2 != 0) {
            int temp = currentStrikerIdx;
            currentStrikerIdx = currentNonStrikerIdx;
            currentNonStrikerIdx = temp;
          }
        }

        if (targetToWin != null && totalRuns >= targetToWin) break; 
      }

      if (totalWickets >= 10 || (targetToWin != null && totalRuns >= targetToWin)) break;

      int temp = currentStrikerIdx;
      currentStrikerIdx = currentNonStrikerIdx;
      currentNonStrikerIdx = temp;
    }

    double finalOvers = (totalBalls ~/ 6) + ((totalBalls % 6) / 10);

    return {
      'runs': totalRuns,
      'wickets': totalWickets,
      'overs': finalOvers,
      'logs': logs,
      'batterStats': batterStats,
      'bowlerStats': bowlerStats,
      'battingOrder': battingRoster.map((p) => p['name'] as String).toList(),
      'bowlingOrder': bowlingRoster.where((p) => p['role'] == 'BOWL' || p['role'] == 'AR').map((p) => p['name'] as String).toList()
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        title: const Text('V3.5 AI Captain Simulator', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF1E1E1E),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text("Select Match Pitch Condition:", style: TextStyle(color: Colors.white70, fontSize: 15)),
                DropdownButton<String>(
                  value: selectedPitch,
                  dropdownColor: const Color(0xFF1E1E1E),
                  style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold),
                  items: ["Flat", "Seam", "Spin"].map((pitch) => DropdownMenuItem(value: pitch, child: Text("$pitch Track"))).toList(),
                  onChanged: (val) => setState(() => selectedPitch = val!),
                )
              ],
            ),
            const SizedBox(height: 15),

            Card(
              color: const Color(0xFF1E1E1E),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Expanded(child: Text(widget.team1, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold))),
                    const Text("⚡ VS ⚡", style: TextStyle(color: Colors.amber, fontSize: 16, fontWeight: FontWeight.bold)),
                    Expanded(child: Text(widget.team2, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold))),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.greenAccent, 
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))
              ),
              onPressed: _executeInstantSimulation,
              child: const Text('🚀 INSTANT SIMULATE MATCH', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black)),
            ),
            const SizedBox(height: 25),

            if (isMatchPlayed) ...[
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(color: Colors.amber.withOpacity(0.15), border: Border.all(color: Colors.amber), borderRadius: BorderRadius.circular(8)),
                  child: Text(matchResultSummary, textAlign: TextAlign.center, style: const TextStyle(color: Colors.amber, fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 15), 
              
              // --- NEW CODE: AI PRESS CONFERENCE BUTTON ---
              Center(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 24),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))
                  ),
                  icon: const Icon(Icons.mic, color: Colors.white),
                  label: const Text('🎙️ AI PRESS CONFERENCE', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                  onPressed: () {
                    // Compress the match into a data string to pass to Gemini
                    String summary = "$matchResultSummary. Pitch: $selectedPitch. ${widget.team1}: ${innings1Data['runs']}/${innings1Data['wickets']}. ${widget.team2}: ${innings2Data['runs']}/${innings2Data['wickets']}.";
                    Navigator.push(context, MaterialPageRoute(builder: (context) => AIPressConferenceScreen(matchSummary: summary)));
                  },
                ),
              ),
              // --- END NEW CODE ---

              const SizedBox(height: 25),

              DefaultTabController(
                length: 2,
                child: Column(
                  children: [
                    const TabBar(
                      labelColor: Colors.amber,
                      unselectedLabelColor: Colors.grey,
                      indicatorColor: Colors.amber,
                      tabs: [
                        Tab(text: "1st Innings"),
                        Tab(text: "2nd Innings"),
                      ],
                    ),
                    const SizedBox(height: 15),
                    SizedBox(
                      height: 800, 
                      child: TabBarView(
                        children: [
                          _buildInningsDashboard(widget.team1, innings1Data),
                          _buildInningsDashboard(widget.team2, innings2Data),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ]
          ],
        ),
      ),
    );
  }

  Widget _buildInningsDashboard(String teamName, Map<String, dynamic> data) {
    if (data.isEmpty) return const SizedBox();

    List<String> logs = List<String>.from(data['logs']);
    Map<String, Map<String, dynamic>> batterStats = data['batterStats'];
    Map<String, Map<String, dynamic>> bowlerStats = data['bowlerStats'];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFF1E1E1E), borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(teamName, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              Text("${data['runs']} / ${data['wickets']} (${data['overs']} ov)", style: const TextStyle(color: Colors.greenAccent, fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          const Divider(color: Colors.grey, height: 20),

          // --- BATTING SCORECARD ---
          const Text("BATTERS", style: TextStyle(color: Colors.amber, fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 5),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 30,
              dataRowMinHeight: 30,
              dataRowMaxHeight: 35,
              columnSpacing: 20,
              columns: const [
                DataColumn(label: Text('Batter', style: TextStyle(color: Colors.grey))),
                DataColumn(label: Text('', style: TextStyle(color: Colors.grey))), 
                DataColumn(label: Text('R', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white))),
                DataColumn(label: Text('B', style: TextStyle(color: Colors.grey))),
                DataColumn(label: Text('4s', style: TextStyle(color: Colors.grey))),
                DataColumn(label: Text('6s', style: TextStyle(color: Colors.grey))),
                DataColumn(label: Text('SR', style: TextStyle(color: Colors.grey))),
              ],
              rows: (data['battingOrder'] as List<String>).where((p) => batterStats[p]!['balls'] > 0 || batterStats[p]!['dismissal'] != 'not out').map((p) {
                var stats = batterStats[p]!;
                double sr = stats['balls'] > 0 ? (stats['runs'] / stats['balls']) * 100 : 0.0;
                return DataRow(cells: [
                  DataCell(Text(p, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                  DataCell(Text(stats['dismissal'], style: TextStyle(color: stats['dismissal'] == 'not out' ? Colors.greenAccent : Colors.redAccent, fontSize: 11))),
                  DataCell(Text('${stats['runs']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                  DataCell(Text('${stats['balls']}', style: const TextStyle(color: Colors.white70))),
                  DataCell(Text('${stats['fours']}', style: const TextStyle(color: Colors.white70))),
                  DataCell(Text('${stats['sixes']}', style: const TextStyle(color: Colors.white70))),
                  DataCell(Text(sr.toStringAsFixed(1), style: const TextStyle(color: Colors.white70))),
                ]);
              }).toList(),
            ),
          ),
          const SizedBox(height: 15),

          // --- BOWLING SCORECARD ---
          const Text("BOWLERS", style: TextStyle(color: Colors.amber, fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 5),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 30,
              dataRowMinHeight: 30,
              dataRowMaxHeight: 35,
              columnSpacing: 25,
              columns: const [
                DataColumn(label: Text('Bowler', style: TextStyle(color: Colors.grey))),
                DataColumn(label: Text('O', style: TextStyle(color: Colors.grey))),
                DataColumn(label: Text('R', style: TextStyle(color: Colors.grey))),
                DataColumn(label: Text('W', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white))),
                DataColumn(label: Text('Econ', style: TextStyle(color: Colors.grey))),
              ],
              rows: (data['bowlingOrder'] as List<String>).where((p) => bowlerStats[p]!['balls'] > 0).map((p) {
                var stats = bowlerStats[p]!;
                int balls = stats['balls'];
                String oversStr = "${balls ~/ 6}.${balls % 6}";
                double econ = balls > 0 ? (stats['runs'] / balls) * 6 : 0.0;
                return DataRow(cells: [
                  DataCell(Text(p, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                  DataCell(Text(oversStr, style: const TextStyle(color: Colors.white70))),
                  DataCell(Text('${stats['runs']}', style: const TextStyle(color: Colors.white70))),
                  DataCell(Text('${stats['wickets']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                  DataCell(Text(econ.toStringAsFixed(1), style: const TextStyle(color: Colors.white70))),
                ]);
              }).toList(),
            ),
          ),
          
          const Divider(color: Colors.grey, height: 30),
          const Text("🔥 COMMENTARY LOG:", style: TextStyle(color: Colors.grey, fontSize: 12, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          
          // --- COMMENTARY STREAM ---
          Expanded(
            child: ListView.builder(
              itemCount: logs.length,
              itemBuilder: (context, index) {
                String logLine = logs[logs.length - 1 - index];
                bool isWicket = logLine.contains("OUT!");
                bool isBoundary = logLine.contains("4 run") || logLine.contains("6 run");
                bool isAiDecision = logLine.contains("🤖 AI CAPTAIN");
                
                Color textColor = Colors.white70;
                if (isWicket) textColor = Colors.redAccent;
                if (isBoundary) textColor = Colors.greenAccent;
                if (isAiDecision) textColor = Colors.amberAccent;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3.0),
                  child: Text(
                    logLine, 
                    style: TextStyle(
                      color: textColor, 
                      fontSize: 13,
                      fontWeight: (isWicket || isBoundary || isAiDecision) ? FontWeight.bold : FontWeight.normal
                    )
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}