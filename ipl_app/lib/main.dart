import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';
import 'dart:math';
import 'package:flutter/material.dart';
import 'screens/live_match_simulator_screen.dart';
import 'screens/auction_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
  runApp(const IPLSimulatorApp());
}

class IPLSimulatorApp extends StatelessWidget {
  const IPLSimulatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'IPL Engine',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF121212),
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF1E1E1E)),
      ),
      home: const MainNavigator(),
    );
  }
}

// -------------------------------------------------------------
// 🧭 THE MAIN NAVIGATOR 
// -------------------------------------------------------------
class MainNavigator extends StatefulWidget {
  const MainNavigator({super.key});
  @override
  State<MainNavigator> createState() => _MainNavigatorState();
}

class _MainNavigatorState extends State<MainNavigator> {
  int _currentIndex = 0;

  // 1. Add TournamentHubScreen to your list of screens
  final List<Widget> _screens = [
    const AuctionScreen(),
    const DraftRoomScreen(),
    const MyFranchiseScreen(),
    const MatchSetupScreen(),
    const MathLabScreen(),
    const LiveMatchSimulatorScreen(), 
    const TournamentHubScreen(), // <-- Added here!
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _currentIndex,
        selectedItemColor: Colors.amber,
        unselectedItemColor: Colors.grey,
        backgroundColor: const Color(0xFF1E1E1E),
        onTap: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.gavel), label: 'Auction'),
          BottomNavigationBarItem(icon: Icon(Icons.person_add), label: 'Draft'),
          BottomNavigationBarItem(icon: Icon(Icons.shield), label: 'Franchise'),
          BottomNavigationBarItem(icon: Icon(Icons.format_list_numbered), label: 'Setup'),
          BottomNavigationBarItem(icon: Icon(Icons.calculate), label: 'Math Lab'),
          BottomNavigationBarItem(icon: Icon(Icons.sports_esports), label: 'Match'),
          BottomNavigationBarItem(icon: Icon(Icons.emoji_events), label: 'Hub'), // <-- Added bottom nav icon here!
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// 🏢 TAB 1: THE DRAFT ROOM
// -------------------------------------------------------------
class DraftRoomScreen extends StatefulWidget {
  const DraftRoomScreen({super.key});
  @override
  State<DraftRoomScreen> createState() => _DraftRoomScreenState();
}

class _DraftRoomScreenState extends State<DraftRoomScreen> {
  String searchQuery = "";
  final Map<String, String> iplTeams = {
    'csk': 'Chennai Super Kings', 'mi': 'Mumbai Indians', 'rcb': 'Royal Challengers Bengaluru',
    'kkr': 'Kolkata Knight Riders', 'srh': 'Sunrisers Hyderabad', 'rr': 'Rajasthan Royals',
    'dc': 'Delhi Capitals', 'pbks': 'Punjab Kings', 'lsg': 'Lucknow Super Giants', 'gt': 'Gujarat Titans', 'tbd': 'Free Agent (TBD)'
  };

  Color _getRoleColor(String role) {
    String upperRole = role.toUpperCase();
    if (upperRole.contains('AR')) return Colors.purpleAccent;
    if (upperRole.contains('BAT')) return Colors.blueAccent;
    if (upperRole.contains('BOWL')) return Colors.redAccent;
    if (upperRole.contains('WK')) return Colors.orangeAccent;
    return Colors.grey;
  }

  Future<void> _draftPlayer(String playerId, String teamId) async {
    try {
      await FirebaseFirestore.instance.collection('players').doc(playerId).update({'team_id': teamId});
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Drafted to ${teamId.toUpperCase()}!'), backgroundColor: Colors.green, duration: const Duration(seconds: 1)));
      }
    } catch (e) { print("Error: $e"); }
  }

  void _showDraftDialog(BuildContext context, Map<String, dynamic> player, String playerId) {
    showModalBottomSheet(
      context: context, backgroundColor: const Color(0xFF1E1E1E),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Draft ${player['name']}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.amber)),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.builder(
                  itemCount: iplTeams.length,
                  itemBuilder: (context, index) {
                    String teamId = iplTeams.keys.elementAt(index);
                    String teamName = iplTeams.values.elementAt(index);
                    return ListTile(
                      title: Text(teamName, style: const TextStyle(color: Colors.white)),
                      trailing: const Icon(Icons.add_circle_outline, color: Colors.amber),
                      onTap: () => _draftPlayer(playerId, teamId),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Draft Room', style: TextStyle(fontWeight: FontWeight.bold)), elevation: 0),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              onChanged: (value) => setState(() => searchQuery = value.toLowerCase()),
              decoration: InputDecoration(hintText: 'Search Free Agents...', prefixIcon: const Icon(Icons.search, color: Colors.amber), filled: true, fillColor: Colors.grey[900], border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none)),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('players').snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator(color: Colors.amber));
                var filteredPlayers = snapshot.data!.docs.where((doc) {
                  var data = doc.data() as Map<String, dynamic>;
                  return (data['name'] ?? '').toString().toLowerCase().contains(searchQuery);
                }).toList();
                filteredPlayers.sort((a, b) => ((a.data() as Map)['name'] ?? '').compareTo((b.data() as Map)['name'] ?? ''));

                return ListView.builder(
                  itemCount: filteredPlayers.length,
                  itemBuilder: (context, index) {
                    var doc = filteredPlayers[index];
                    var data = doc.data() as Map<String, dynamic>;
                    String role = data['role'] ?? data['Role'] ?? 'N/A';
                    String teamId = data['team_id'] ?? 'tbd';
                    
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      color: teamId == 'tbd' ? const Color(0xFF1E1E1E) : const Color(0xFF2A3A4A),
                      child: ListTile(
                        onTap: () => _showDraftDialog(context, data, doc.id),
                        leading: CircleAvatar(backgroundColor: _getRoleColor(role), child: Text(role.length >= 2 ? role.substring(0, 2).toUpperCase() : role, style: const TextStyle(color: Colors.white, fontSize: 12))),
                        title: Text(data['name'] ?? 'Unknown', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        subtitle: Text('Team: ${teamId.toUpperCase()}', style: TextStyle(color: teamId == 'tbd' ? Colors.grey : Colors.amberAccent)),
                        trailing: Text(data['Internal Score']?.toString() ?? data['internal_score']?.toString() ?? '0', style: const TextStyle(color: Colors.amber, fontSize: 18, fontWeight: FontWeight.bold)),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// 🛡️ TAB 2: MY FRANCHISE 
// -------------------------------------------------------------
class MyFranchiseScreen extends StatefulWidget {
  const MyFranchiseScreen({super.key});
  @override
  State<MyFranchiseScreen> createState() => _MyFranchiseScreenState();
}

class _MyFranchiseScreenState extends State<MyFranchiseScreen> {
  String selectedTeam = 'mi';

  final Map<String, String> iplTeams = {
    'csk': 'Chennai Super Kings', 'mi': 'Mumbai Indians', 'rcb': 'Royal Challengers Bengaluru',
    'kkr': 'Kolkata Knight Riders', 'srh': 'Sunrisers Hyderabad', 'rr': 'Rajasthan Royals',
    'dc': 'Delhi Capitals', 'pbks': 'Punjab Kings', 'lsg': 'Lucknow Super Giants', 'gt': 'Gujarat Titans'
  };

  Color _getRoleColor(String role) {
    String upperRole = role.toUpperCase();
    if (upperRole.contains('AR')) return Colors.purpleAccent;
    if (upperRole.contains('BAT')) return Colors.blueAccent;
    if (upperRole.contains('BOWL')) return Colors.redAccent;
    if (upperRole.contains('WK')) return Colors.orangeAccent;
    return Colors.grey;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Franchise', style: TextStyle(fontWeight: FontWeight.bold)), elevation: 0),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16.0), color: const Color(0xFF1E1E1E),
            child: DropdownButtonFormField<String>(
              initialValue: selectedTeam,
              decoration: InputDecoration(filled: true, fillColor: Colors.grey[900], border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none)),
              dropdownColor: Colors.grey[900],
              items: iplTeams.entries.map((entry) => DropdownMenuItem(value: entry.key, child: Text(entry.value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)))).toList(),
              onChanged: (value) => setState(() => selectedTeam = value!),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('players').where('team_id', isEqualTo: selectedTeam).snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: Colors.amber));
                var teamPlayers = snapshot.data?.docs ?? [];
                if (teamPlayers.isEmpty) return const Center(child: Text('No players drafted to this team yet.', style: TextStyle(color: Colors.grey)));
                teamPlayers.sort((a, b) => (int.tryParse((b.data() as Map)['Internal Score']?.toString() ?? '0') ?? 0).compareTo(int.tryParse((a.data() as Map)['Internal Score']?.toString() ?? '0') ?? 0));

                return ListView.builder(
                  itemCount: teamPlayers.length,
                  itemBuilder: (context, index) {
                    var data = teamPlayers[index].data() as Map<String, dynamic>;
                    String role = data['role'] ?? data['Role'] ?? 'N/A';
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), color: const Color(0xFF2A3A4A),
                      child: ListTile(
                        leading: CircleAvatar(backgroundColor: _getRoleColor(role), child: Text(role.length >= 2 ? role.substring(0, 2).toUpperCase() : role, style: const TextStyle(color: Colors.white, fontSize: 12))),
                        title: Text(data['name'] ?? 'Unknown', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        subtitle: Text(role.toUpperCase(), style: TextStyle(color: Colors.grey[400])),
                        trailing: Text(data['Internal Score']?.toString() ?? '0', style: const TextStyle(color: Colors.amber, fontSize: 20, fontWeight: FontWeight.bold)),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// 🏏 TAB 3: MATCH SETUP 
// -------------------------------------------------------------
class MatchSetupScreen extends StatefulWidget {
  const MatchSetupScreen({super.key});
  @override
  State<MatchSetupScreen> createState() => _MatchSetupScreenState();
}

class _MatchSetupScreenState extends State<MatchSetupScreen> {
  String selectedTeam = 'mi';
  List<Map<String, dynamic>> playingXI = [];
  Map<String, dynamic> savedBowlingCard = {}; 
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchRoster();
  }

  Future<void> _fetchRoster() async {
    setState(() => isLoading = true);

    try {
      var lineupDoc = await FirebaseFirestore.instance.collection('lineups').doc(selectedTeam).get();

      if (lineupDoc.exists && lineupDoc.data()!.containsKey('playingXI')) {
        List<dynamic> savedXI = lineupDoc.data()!['playingXI'];
        
        Map<String, dynamic> fetchedBowlingCard = lineupDoc.data()!.containsKey('bowling_card') 
            ? lineupDoc.data()!['bowling_card'] 
            : {};

        setState(() {
          playingXI = List<Map<String, dynamic>>.from(savedXI);
          savedBowlingCard = fetchedBowlingCard; 
          isLoading = false;
        });
      } else {
        var snapshot = await FirebaseFirestore.instance.collection('players').where('team_id', isEqualTo: selectedTeam).get();
        List<Map<String, dynamic>> fetchedPlayers = snapshot.docs.map((doc) {
          var data = doc.data();
          data['id'] = doc.id;
          return data;
        }).toList();

        fetchedPlayers.sort((a, b) => (int.tryParse(b['Internal Score']?.toString() ?? '0') ?? 0)
            .compareTo(int.tryParse(a['Internal Score']?.toString() ?? '0') ?? 0));

        setState(() {
          playingXI = fetchedPlayers;
          savedBowlingCard = {}; 
          isLoading = false;
        });
      }
    } catch (e) {
      print("Error fetching: $e");
      setState(() => isLoading = false);
    }
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final player = playingXI.removeAt(oldIndex);
      playingXI.insert(newIndex, player);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Set Batting Order', style: TextStyle(fontWeight: FontWeight.bold)),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.arrow_forward_ios, color: Colors.amber),
            onPressed: () {
              if (playingXI.length < 11) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Need 11 players!'), backgroundColor: Colors.red));
                return;
              }
              Navigator.push(context, MaterialPageRoute(builder: (context) => BowlingSetupScreen(
                teamName: selectedTeam, 
                playingXI: playingXI,
                initialBowlingCard: savedBowlingCard,
              )));
            },
          )
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16.0), color: const Color(0xFF1E1E1E),
            child: DropdownButtonFormField<String>(
              initialValue: selectedTeam,
              decoration: InputDecoration(filled: true, fillColor: Colors.grey[900], border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none)),
              dropdownColor: Colors.grey[900],
              items: const [
                DropdownMenuItem(value: 'mi', child: Text('Mumbai Indians')),
                DropdownMenuItem(value: 'rcb', child: Text('Royal Challengers Bengaluru')),
                DropdownMenuItem(value: 'csk', child: Text('Chennai Super Kings')),
              ],
              onChanged: (value) {
                setState(() {
                  selectedTeam = value!;
                  _fetchRoster(); 
                });
              },
            ),
          ),
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator(color: Colors.amber))
                : ReorderableListView.builder(
                    buildDefaultDragHandles: false, 
                    itemCount: playingXI.length,
                    onReorder: _onReorder,
                    itemBuilder: (context, index) {
                      var player = playingXI[index];
                      String role = player['role'] ?? player['Role'] ?? 'N/A';
                      
                      return ReorderableDragStartListener(
                        key: ValueKey(player['id']),
                        index: index,
                        child: Card(
                          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), color: const Color(0xFF2A3A4A),
                          child: ListTile(
                            leading: CircleAvatar(backgroundColor: Colors.grey[800], child: Text('${index + 1}', style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold))),
                            title: Text(player['name'] ?? 'Unknown', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                            subtitle: Text(role.toUpperCase(), style: TextStyle(color: Colors.grey[400])),
                          ),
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

// -------------------------------------------------------------
// 🎯 TAB 3.5: THE BOWLING CARD (V3.3 4-Pitch Engine)
// -------------------------------------------------------------
class BowlingSetupScreen extends StatefulWidget {
  final String teamName;
  final List<Map<String, dynamic>> playingXI;
  final Map<String, dynamic> initialBowlingCard; 

  const BowlingSetupScreen({super.key, required this.teamName, required this.playingXI, required this.initialBowlingCard});

  @override
  State<BowlingSetupScreen> createState() => _BowlingSetupScreenState();
}

class _BowlingSetupScreenState extends State<BowlingSetupScreen> {
  String selectedPitch = 'neutral';
  final List<String> pitchTypes = ['neutral', 'flat', 'pace', 'spin'];
  
  // V3.3 Data Structure: 4 different plans
  Map<String, Map<int, String>> pitchPlans = {
    'neutral': {},
    'flat': {},
    'pace': {},
    'spin': {}
  };

  @override
  void initState() {
    super.initState();
    // Load existing data (handling migration from old 1-pitch format to new 4-pitch format)
    if (widget.initialBowlingCard.containsKey('neutral')) {
      for (String pitch in pitchTypes) {
        if (widget.initialBowlingCard[pitch] != null) {
          (widget.initialBowlingCard[pitch] as Map).forEach((overStr, playerId) {
            pitchPlans[pitch]![int.parse(overStr)] = playerId.toString();
          });
        }
      }
    } else {
      // If old format exists, copy it to all 4 pitches as a starting template
      widget.initialBowlingCard.forEach((overStr, playerId) {
        for (String pitch in pitchTypes) {
          pitchPlans[pitch]![int.parse(overStr)] = playerId.toString();
        }
      });
    }
  }

  int _getOversBowled(String playerId, String pitch) {
    return pitchPlans[pitch]!.values.where((id) => id == playerId).length;
  }

  void _assignBowler(int over, String playerId) {
    if (_getOversBowled(playerId, selectedPitch) >= 4 && pitchPlans[selectedPitch]![over] != playerId) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Quota Full! Max 4 overs.'), backgroundColor: Colors.redAccent));
      return;
    }
    if ((over > 1 && pitchPlans[selectedPitch]![over - 1] == playerId) || 
        (over < 20 && pitchPlans[selectedPitch]![over + 1] == playerId)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invalid! Bowler cannot bowl consecutive overs.'), backgroundColor: Colors.orange));
      return;
    }
    setState(() { pitchPlans[selectedPitch]![over] = playerId; });
  }

  Future<void> _saveMatchSetupToCloud() async {
    // V3.3 Audit: Must fill out ALL 4 plans
    for (String pitch in pitchTypes) {
      if (pitchPlans[pitch]!.length < 20) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Missing overs in ${pitch.toUpperCase()} plan!'), backgroundColor: Colors.orange));
        return;
      }
    }

    try {
      Map<String, dynamic> firebaseBowlingCard = {};
      for (String pitch in pitchTypes) {
        Map<String, String> pitchMap = {};
        pitchPlans[pitch]!.forEach((key, value) => pitchMap[key.toString()] = value);
        firebaseBowlingCard[pitch] = pitchMap;
      }

      await FirebaseFirestore.instance.collection('lineups').doc(widget.teamName).update({
        'playingXI': widget.playingXI,
        'bowling_card': firebaseBowlingCard,
        'last_updated': FieldValue.serverTimestamp(),
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('V3.3 TACTICS SAVED!'), backgroundColor: Colors.green, duration: Duration(seconds: 2)));
      }
    } catch (e) {
      print("Failed to save: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    List<Map<String, dynamic>> potentialBowlers = widget.playingXI.where((p) {
      String role = (p['role'] ?? p['Role'] ?? '').toUpperCase();
      return role.contains('BOWL') || role.contains('AR');
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('4-Pitch Bowling Tactics', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)), 
        elevation: 0, backgroundColor: const Color(0xFF1E1E1E),
        actions: [
          IconButton(icon: const Icon(Icons.check_circle, color: Colors.greenAccent, size: 28), onPressed: _saveMatchSetupToCloud)
        ],
      ),
      body: Column(
        children: [
          // V3.3 Pitch Selection Tabs
          Container(
            color: const Color(0xFF2A3A4A),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: pitchTypes.map((pitch) => ChoiceChip(
                label: Text(pitch.toUpperCase(), style: TextStyle(fontWeight: FontWeight.bold, color: selectedPitch == pitch ? Colors.black : Colors.white)),
                selected: selectedPitch == pitch,
                selectedColor: Colors.amber,
                backgroundColor: const Color(0xFF1E1E1E),
                onSelected: (bool selected) {
                  if (selected) setState(() => selectedPitch = pitch);
                },
              )).toList(),
            ),
          ),
          Container(padding: const EdgeInsets.all(8), width: double.infinity, color: Colors.black26, child: Text("Currently editing: ${selectedPitch.toUpperCase()} PITCH", style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
          Expanded(
            child: ListView.builder(
              itemCount: 20,
              itemBuilder: (context, index) {
                int overNumber = index + 1;
                String? currentBowlerId = pitchPlans[selectedPitch]![overNumber];

                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  color: const Color(0xFF1E1E1E),
                  shape: RoundedRectangleBorder(side: BorderSide(color: currentBowlerId == null ? Colors.red.withValues(alpha: 0.3) : Colors.green.withValues(alpha: 0.3), width: 1), borderRadius: BorderRadius.circular(8)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        CircleAvatar(radius: 16, backgroundColor: Colors.grey[800], child: Text('$overNumber', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12))),
                        const SizedBox(width: 16),
                        Expanded(
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true, hint: const Text('Select Bowler...', style: TextStyle(color: Colors.grey)), dropdownColor: const Color(0xFF2A3A4A),
                              value: currentBowlerId, icon: const Icon(Icons.sports_baseball, color: Colors.amber, size: 20),
                              items: widget.playingXI.map((player) {
                                int oversLeft = 4 - _getOversBowled(player['id'], selectedPitch);
                                bool isBowler = potentialBowlers.contains(player);
                                return DropdownMenuItem<String>(
                                  value: player['id'],
                                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(player['name'], style: TextStyle(color: isBowler ? Colors.white : Colors.grey[500])), Text('$oversLeft left', style: TextStyle(color: oversLeft == 0 ? Colors.red : Colors.amber, fontSize: 12))]),
                                );
                              }).toList(),
                              onChanged: (val) { if (val != null) _assignBowler(overNumber, val); },
                            ),
                          ),
                        ),
                      ],
                    ),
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

// -------------------------------------------------------------
// 🧮 TAB 4: THE MATH LAB (1v1 Simulator)
// -------------------------------------------------------------
class MathLabScreen extends StatefulWidget {
  const MathLabScreen({super.key});

  @override
  State<MathLabScreen> createState() => _MathLabScreenState();
}

class _MathLabScreenState extends State<MathLabScreen> {
  List<Map<String, dynamic>> allPlayers = [];
  Map<String, dynamic>? selectedBatter;
  Map<String, dynamic>? selectedBowler;
  String selectedPitch = 'pace'; 
  String simulationResult = '-';
  String calculationDetails = 'Select players and simulate a ball!';
  Color resultColor = Colors.grey;

  @override
  void initState() {
    super.initState();
    _fetchAllPlayers();
  }

  Future<void> _fetchAllPlayers() async {
    var snapshot = await FirebaseFirestore.instance.collection('players').get();
    List<Map<String, dynamic>> fetched = snapshot.docs.map((doc) {
      var data = doc.data();
      data['id'] = doc.id;
      return data;
    }).toList();
    fetched.sort((a, b) => (a['name'] ?? '').compareTo(b['name'] ?? ''));
    setState(() { allPlayers = fetched; });
  }

  void _simulateBall() {
    if (selectedBatter == null || selectedBowler == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a Batter and a Bowler!')));
      return;
    }
    int batStat = int.tryParse(selectedBatter!['bat_$selectedPitch']?.toString() ?? '50') ?? 50;
    int bowlStat = int.tryParse(selectedBowler!['bowl_$selectedPitch']?.toString() ?? '50') ?? 50;
    int skillGap = batStat - bowlStat; 
    int diceRoll = Random().nextInt(100) + 1;
    int finalScore = diceRoll + skillGap;
    String outcome; Color color;

    if (finalScore <= 5) { outcome = 'W'; color = Colors.redAccent; }
    else if (finalScore <= 35) { outcome = '0'; color = Colors.grey; }
    else if (finalScore <= 75) { outcome = '1'; color = Colors.lightBlueAccent; }
    else if (finalScore <= 83) { outcome = '2'; color = Colors.blueAccent; }
    else if (finalScore <= 93) { outcome = '4'; color = Colors.greenAccent; }
    else { outcome = '6'; color = Colors.amber; }

    setState(() {
      simulationResult = outcome;
      resultColor = color;
      calculationDetails = "Dice Roll: $diceRoll\nBatter Skill ($selectedPitch): $batStat\nBowler Skill ($selectedPitch): $bowlStat\nSkill Advantage: ${skillGap > 0 ? '+$skillGap to Batter' : '$skillGap to Bowler'}\nFinal Calculation: $finalScore -> Result: $outcome";
    });
  }

  @override
  Widget build(BuildContext context) {
    List<Map<String, dynamic>> batters = allPlayers.where((p) => p['role'] != 'BOWL').toList();
    List<Map<String, dynamic>> bowlers = allPlayers.where((p) => p['role'] != 'BAT' && p['role'] != 'WK').toList();

    return Scaffold(
      appBar: AppBar(title: const Text('1v1 Math Lab', style: TextStyle(fontWeight: FontWeight.bold)), elevation: 0),
      body: allPlayers.isEmpty 
        ? const Center(child: CircularProgressIndicator(color: Colors.amber))
        : SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('BATTER', style: TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  DropdownMenu<Map<String, dynamic>>(
                    expandedInsets: EdgeInsets.zero, enableFilter: true, requestFocusOnTap: true,
                    leadingIcon: const Icon(Icons.search, color: Colors.blueAccent), hintText: 'Type to search for a Batter...', textStyle: const TextStyle(color: Colors.white),
                    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: const Color(0xFF1E1E1E), border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none)),
                    dropdownMenuEntries: batters.map((b) => DropdownMenuEntry(value: b, label: b['name'])).toList(),
                    onSelected: (val) => setState(() => selectedBatter = val),
                  ),
                  const SizedBox(height: 16),
                  const Text('PITCH CONDITIONS', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: selectedPitch, dropdownColor: const Color(0xFF2A3A4A),
                    decoration: InputDecoration(filled: true, fillColor: const Color(0xFF1E1E1E), border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none)),
                    items: const [DropdownMenuItem(value: 'flat', child: Text('Flat Pitch (Batting Paradise)')), DropdownMenuItem(value: 'spin', child: Text('Spin Pitch (Dustbowl)')), DropdownMenuItem(value: 'pace', child: Text('Pace Pitch (Green Top)'))],
                    onChanged: (val) => setState(() => selectedPitch = val!),
                  ),
                  const SizedBox(height: 16),
                  const Text('BOWLER', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  DropdownMenu<Map<String, dynamic>>(
                    expandedInsets: EdgeInsets.zero, enableFilter: true, requestFocusOnTap: true,
                    leadingIcon: const Icon(Icons.search, color: Colors.redAccent), hintText: 'Type to search for a Bowler...', textStyle: const TextStyle(color: Colors.white),
                    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: const Color(0xFF1E1E1E), border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none)),
                    dropdownMenuEntries: bowlers.map((b) => DropdownMenuEntry(value: b, label: b['name'])).toList(),
                    onSelected: (val) => setState(() => selectedBowler = val),
                  ),
                  const SizedBox(height: 32),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.amber, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                    onPressed: _simulateBall, child: const Text('SIMULATE BALL', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black)),
                  ),
                  const SizedBox(height: 32),
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(color: const Color(0xFF1E1E1E), borderRadius: BorderRadius.circular(16), border: Border.all(color: resultColor, width: 2)),
                    child: Column(
                      children: [
                        const Text('OUTCOME', style: TextStyle(color: Colors.grey, letterSpacing: 2)),
                        Text(simulationResult, style: TextStyle(fontSize: 72, fontWeight: FontWeight.bold, color: resultColor)),
                        const Divider(color: Colors.grey),
                        const SizedBox(height: 8),
                        Text(calculationDetails, style: const TextStyle(color: Colors.white70, fontFamily: 'monospace', height: 1.5), textAlign: TextAlign.center),
                      ],
                    ),
                  )
                ],
              ),
            ),
          ),
    );
  }
}

// -------------------------------------------------------------
// 🏆 TOURNAMENT HUB, SIMULATOR & POINTS TABLE
// -------------------------------------------------------------
class TournamentHubScreen extends StatefulWidget {
  const TournamentHubScreen({super.key});

  @override
  State<TournamentHubScreen> createState() => _TournamentHubScreenState();
}

class _TournamentHubScreenState extends State<TournamentHubScreen> {
  final TextEditingController _tournamentNameController = TextEditingController(text: "Friends IPL 2026");
  int numberOfTeams = 6;
  String generatedTournamentCode = "";
  bool isSimulatingTournament = false;
  
  final Map<String, String> availableFranchises = {
    'mi': 'Mumbai Indians (MI)',
    'rcb': 'Royal Challengers Bengaluru (RCB)',
    'csk': 'Chennai Super Kings (CSK)',
    'kkr': 'Kolkata Knight Riders (KKR)',
    'srh': 'Sunrisers Hyderabad (SRH)',
    'rr': 'Rajasthan Royals (RR)',
    'dc': 'Delhi Capitals (DC)',
    'pbks': 'Punjab Kings (PBKS)',
    'lsg': 'Lucknow Super Giants (LSG)',
    'gt': 'Gujarat Titans (GT)',
  };

  final List<Map<String, dynamic>> participantSlots = [
    {'managerController': TextEditingController(text: 'Aakash'), 'team': 'mi'},
    {'managerController': TextEditingController(text: 'Friend 2'), 'team': 'rcb'},
    {'managerController': TextEditingController(text: 'Friend 3'), 'team': 'csk'},
    {'managerController': TextEditingController(text: 'Friend 4'), 'team': 'kkr'},
    {'managerController': TextEditingController(text: 'Friend 5'), 'team': 'srh'},
    {'managerController': TextEditingController(text: 'Friend 6'), 'team': 'rr'},
    {'managerController': TextEditingController(text: 'Friend 7'), 'team': 'dc'},
    {'managerController': TextEditingController(text: 'Friend 8'), 'team': 'pbks'},
    {'managerController': TextEditingController(text: 'Friend 9'), 'team': 'lsg'},
    {'managerController': TextEditingController(text: 'Friend 10'), 'team': 'gt'},
  ];

  List<Map<String, dynamic>> generatedFixtures = [];
  Map<String, Map<String, dynamic>> pointsTable = {};

  void _generateTournamentAndFixtures() {
    List<String> activeTeams = participantSlots.take(numberOfTeams).map((p) => p['team'].toString()).toList();
    
    if (activeTeams.toSet().length != activeTeams.length) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('⚠️ Error: Each slot must have a unique franchise!'), backgroundColor: Colors.red),
      );
      return;
    }

    String randomCode = "IPL-${DateTime.now().year}-${Random().nextInt(8999) + 1000}";
    List<Map<String, dynamic>> fixtures = [];
    Map<String, Map<String, dynamic>> initialTable = {};
    
    for (String team in activeTeams) {
      initialTable[team] = {'played': 0, 'won': 0, 'lost': 0, 'points': 0, 'nrr': 0.0};
    }

    int matchId = 1;
    for (int leg = 1; leg <= 2; leg++) {
      for (int i = 0; i < activeTeams.length; i++) {
        for (int j = 0; j < activeTeams.length; j++) {
          if (i != j) {
            fixtures.add({
              'matchNo': matchId++,
              'team1': activeTeams[i],
              'team2': activeTeams[j],
              'played': false,
              'result': 'Scheduled',
              'score1': '',
              'score2': ''
            });
          }
        }
      }
    }

    setState(() {
      generatedTournamentCode = randomCode;
      generatedFixtures = fixtures;
      pointsTable = initialTable;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Tournament Created! Code: $randomCode'), backgroundColor: Colors.green),
    );
  }

  // Helper simulation logic tied to our V3.3 Engine
  Map<String, dynamic> _runQuickMatchSimulation(String team1, String team2) {
    // Quick probabilistic score generation based on standard V3.3 team power baselines
    int runs1 = 150 + Random().nextInt(45);
    int wickets1 = Random().nextInt(8);
    int runs2 = 145 + Random().nextInt(48);
    int wickets2 = Random().nextInt(8);

    if (runs1 == runs2) runs1 += 1; // Prevent ties for simple table calculation

    bool team1Won = runs1 > runs2;
    String winner = team1Won ? team1 : team2;

    return {
      'score1': '$runs1/$wickets1 (20 ov)',
      'score2': '$runs2/$wickets2 (20 ov)',
      'result': '${winner.toUpperCase()} won by ${team1Won ? (runs1 - runs2) : (10 - wickets2)} ${team1Won ? 'runs' : 'wickets'}',
      'winner': winner,
      'loser': team1Won ? team2 : team1,
    };
  }

  void _simulateFullTournament() async {
    setState(() => isSimulatingTournament = true);

    Map<String, Map<String, dynamic>> liveTable = {};
    List<String> activeTeams = participantSlots.take(numberOfTeams).map((p) => p['team'].toString()).toList();
    for (String team in activeTeams) {
      liveTable[team] = {'played': 0, 'won': 0, 'lost': 0, 'points': 0};
    }

    List<Map<String, dynamic>> updatedFixtures = [];

    for (var match in generatedFixtures) {
      String t1 = match['team1'];
      String t2 = match['team2'];

      var simResult = _runQuickMatchSimulation(t1, t2);

      liveTable[simResult['winner']]!['played'] += 1;
      liveTable[simResult['winner']]!['won'] += 1;
      liveTable[simResult['winner']]!['points'] += 2;

      liveTable[simResult['loser']]!['played'] += 1;
      liveTable[simResult['loser']]!['lost'] += 1;

      updatedFixtures.add({
        'matchNo': match['matchNo'],
        'team1': t1,
        'team2': t2,
        'played': true,
        'result': simResult['result'],
        'score1': simResult['score1'],
        'score2': simResult['score2'],
      });
    }

    setState(() {
      generatedFixtures = updatedFixtures;
      pointsTable = liveTable;
      isSimulatingTournament = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('🏆 Tournament Simulation Complete! Check the Points Table.'), backgroundColor: Colors.amber),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Sort points table by Points descending
    var sortedTable = pointsTable.entries.toList()
      ..sort((a, b) => (b.value['points'] as int).compareTo(a.value['points'] as int));

    return Scaffold(
      appBar: AppBar(title: const Text('Tournament Hub & Simulator', style: TextStyle(fontWeight: FontWeight.bold)), elevation: 0),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: const Color(0xFF1E1E1E),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('CREATE / CONFIGURE TOURNAMENT', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, letterSpacing: 1)),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _tournamentNameController,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(labelText: 'Tournament Name', labelStyle: TextStyle(color: Colors.grey), filled: true, fillColor: Color(0xFF121212)),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Number of Participating Teams:', style: TextStyle(color: Colors.white70)),
                        DropdownButton<int>(
                          value: numberOfTeams,
                          dropdownColor: const Color(0xFF1E1E1E),
                          style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold),
                          items: [5, 6, 7, 8, 9, 10].map((val) => DropdownMenuItem(value: val, child: Text('$val Teams'))).toList(),
                          onChanged: (val) => setState(() => numberOfTeams = val!),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('ASSIGN SLOTS, MANAGERS & FRANCHISES', style: TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: numberOfTeams,
              itemBuilder: (context, index) {
                var slot = participantSlots[index];
                return Card(
                  color: const Color(0xFF2A3A4A),
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Row(
                      children: [
                        CircleAvatar(backgroundColor: Colors.amber, child: Text('${index + 1}', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold))),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: slot['managerController'],
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            decoration: const InputDecoration(labelText: 'Manager Name', labelStyle: TextStyle(color: Colors.grey, fontSize: 12), isDense: true, filled: true, fillColor: Color(0xFF121212)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 4,
                          child: DropdownButtonFormField<String>(
                            initialValue: slot['team'],
                            dropdownColor: const Color(0xFF1E1E1E),
                            style: const TextStyle(color: Colors.amberAccent, fontSize: 13, fontWeight: FontWeight.bold),
                            decoration: const InputDecoration(labelText: 'Franchise', labelStyle: TextStyle(color: Colors.grey, fontSize: 12), isDense: true, filled: true, fillColor: Color(0xFF121212)),
                            items: availableFranchises.entries.map((entry) => DropdownMenuItem(value: entry.key, child: Text(entry.value, overflow: TextOverflow.ellipsis))).toList(),
                            onChanged: (val) => setState(() => slot['team'] = val!),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.amber, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
              onPressed: _generateTournamentAndFixtures,
              child: const Text('GENERATE TOURNAMENT & FIXTURES', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black)),
            ),
            const SizedBox(height: 20),

            if (generatedTournamentCode.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: const Color(0xFF1E1E1E), border: Border.all(color: Colors.amber), borderRadius: BorderRadius.circular(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('🔗 TOURNAMENT INVITE READY', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Text('Tournament Code: $generatedTournamentCode', style: const TextStyle(color: Colors.white, fontSize: 16, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.blueAccent),
                      icon: const Icon(Icons.share, color: Colors.white),
                      label: const Text('Copy WhatsApp Invite Message', style: TextStyle(color: Colors.white)),
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invite message copied!'), backgroundColor: Colors.green));
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 25),
              
              // SIMULATE TOURNAMENT BUTTON
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.greenAccent, padding: const EdgeInsets.symmetric(vertical: 18), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                icon: isSimulatingTournament ? const CircularProgressIndicator(color: Colors.black) : const Icon(Icons.play_arrow, color: Colors.black, size: 28),
                label: Text(isSimulatingTournament ? 'SIMULATING MATCHES...' : '🚀 SIMULATE ENTIRE TOURNAMENT', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black)),
                onPressed: isSimulatingTournament ? null : _simulateFullTournament,
              ),
              const SizedBox(height: 30),
            ],

            // 📊 POINTS TABLE
            if (pointsTable.isNotEmpty) ...[
              const Text('POINTS TABLE', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 18)),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(color: const Color(0xFF1E1E1E), borderRadius: BorderRadius.circular(10)),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Team', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('P', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('W', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('L', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Pts', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold))),
                    ],
                    rows: sortedTable.map((entry) {
                      String teamKey = entry.key;
                      var stats = entry.value;
                      return DataRow(cells: [
                        DataCell(Text(teamKey.toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                        DataCell(Text('${stats['played']}', style: const TextStyle(color: Colors.white))),
                        DataCell(Text('${stats['won']}', style: const TextStyle(color: Colors.greenAccent))),
                        DataCell(Text('${stats['lost']}', style: const TextStyle(color: Colors.redAccent))),
                        DataCell(Text('${stats['points']}', style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold))),
                      ]);
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(height: 30),
            ],

            // 📅 FIXTURES & RESULTS SCHEDULE
            if (generatedFixtures.isNotEmpty) ...[
              Text('SCHEDULE & RESULTS (${generatedFixtures.length} Matches)', style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 18)),
              const SizedBox(height: 10),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: generatedFixtures.length,
                itemBuilder: (context, index) {
                  var match = generatedFixtures[index];
                  return Card(
                    color: const Color(0xFF1E1E1E),
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: ListTile(
                      leading: CircleAvatar(backgroundColor: Colors.grey[800], child: Text('M${match['matchNo']}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold))),
                      title: Text('${match['team1'].toString().toUpperCase()} vs ${match['team2'].toString().toUpperCase()}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      subtitle: match['played'] ? Text('${match['score1']} | ${match['score2']}', style: const TextStyle(color: Colors.grey)) : const Text('Upcoming', style: TextStyle(color: Colors.grey)),
                      trailing: SizedBox(
                        width: 130,
                        child: Text(match['result'], style: TextStyle(color: match['played'] ? Colors.amberAccent : Colors.blueGrey, fontSize: 11, fontWeight: FontWeight.bold), textAlign: TextAlign.end, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  );
                },
              ),
            ]
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// 🏟️ TAB 5: THE MATCH SIMULATOR (V3.3 Tactical Engine)
// -------------------------------------------------------------
class MatchSimulatorScreen extends StatefulWidget {
  const MatchSimulatorScreen({super.key});
  @override
  State<MatchSimulatorScreen> createState() => _MatchSimulatorScreenState();
}

class _MatchSimulatorScreenState extends State<MatchSimulatorScreen> {
  String team1 = 'mi'; 
  String team2 = 'rcb'; 
  bool isSimulating = false;
  
  Map<String, dynamic>? innings1Result;
  Map<String, dynamic>? innings2Result;
  String matchLog = "Click button to run Tactical Audit & Simulate!";
  String finalResultString = "";

  final Map<String, String> teamDisplayNames = {
    'csk': 'CSK', 'mi': 'MI', 'rcb': 'RCB', 'kkr': 'KKR', 'srh': 'SRH', 'rr': 'RR', 'dc': 'DC', 'pbks': 'PBKS', 'lsg': 'LSG', 'gt': 'GT'
  };

  @override
  void initState() {
    super.initState();
    _autoSeedLineupsIfEmpty(); 
  }

  // Upgraded Mock Data to include DNA, Hand, and Optimal Positions (V3.3 Rules)
  Future<void> _autoSeedLineupsIfEmpty({bool forceReset = false}) async {
    try {
      var miCheck = await FirebaseFirestore.instance.collection('lineups').doc('mi').get();
      var rcbCheck = await FirebaseFirestore.instance.collection('lineups').doc('rcb').get();

      List<Map<String, dynamic>> mockMI = [
        {'id': 'mi_p1', 'name': 'Rohit Sharma', 'role': 'BAT', 'dna': 'ANCHOR', 'hand': 'RHB', 'opt': [1,2,3,4], 'bat_flat': 85, 'bowl_flat': 50},
        {'id': 'mi_p2', 'name': 'Ishan Kishan', 'role': 'WK', 'dna': 'BASHER', 'hand': 'LHB', 'opt': [1,2,3,4], 'bat_flat': 82, 'bowl_flat': 50},
        {'id': 'mi_p3', 'name': 'Suryakumar Yadav', 'role': 'BAT', 'dna': 'ENFORCER', 'hand': 'RHB', 'opt': [3,4,5,6], 'bat_flat': 94, 'bowl_flat': 50},
        {'id': 'mi_p4', 'name': 'Tilak Varma', 'role': 'BAT', 'dna': 'STABILIZER', 'hand': 'LHB', 'opt': [3,4,5,6], 'bat_flat': 82, 'bowl_flat': 50},
        {'id': 'mi_p5', 'name': 'Hardik Pandya', 'role': 'AR', 'dna': 'FINISHER', 'hand': 'RHB', 'opt': [4,5,6,7], 'bat_flat': 84, 'bowl_flat': 78},
        {'id': 'mi_p6', 'name': 'Tim David', 'role': 'BAT', 'dna': 'FINISHER', 'hand': 'RHB', 'opt': [4,5,6,7], 'bat_flat': 80, 'bowl_flat': 50},
        {'id': 'mi_p7', 'name': 'Romario Shepherd', 'role': 'AR', 'dna': 'FINISHER', 'hand': 'RHB', 'opt': [4,5,6,7], 'bat_flat': 75, 'bowl_flat': 74},
        {'id': 'mi_p8', 'name': 'Gerald Coetzee', 'role': 'BOWL', 'dna': 'ENFORCER_PACE', 'hand': 'RHP', 'opt': [8,9,10,11], 'bat_flat': 60, 'bowl_flat': 80},
        {'id': 'mi_p9', 'name': 'Piyush Chawla', 'role': 'BOWL', 'dna': 'CONTAINMENT', 'hand': 'RHP', 'opt': [8,9,10,11], 'bat_flat': 55, 'bowl_flat': 78},
        {'id': 'mi_p10', 'name': 'Jasprit Bumrah', 'role': 'BOWL', 'dna': 'DEATH_SPEC', 'hand': 'RHP', 'opt': [8,9,10,11], 'bat_flat': 50, 'bowl_flat': 94},
        {'id': 'mi_p11', 'name': 'Akash Madhwal', 'role': 'BOWL', 'dna': 'DEATH_SPEC', 'hand': 'RHP', 'opt': [8,9,10,11], 'bat_flat': 50, 'bowl_flat': 76},
      ];

      List<Map<String, dynamic>> mockRCB = [
        {'id': 'rcb_p1', 'name': 'Virat Kohli', 'role': 'BAT', 'dna': 'ANCHOR', 'hand': 'RHB', 'opt': [1,2,3,4], 'bat_flat': 94, 'bowl_flat': 50},
        {'id': 'rcb_p2', 'name': 'Faf du Plessis', 'role': 'BAT', 'dna': 'ANCHOR', 'hand': 'RHB', 'opt': [1,2,3,4], 'bat_flat': 84, 'bowl_flat': 50},
        {'id': 'rcb_p3', 'name': 'Rajat Patidar', 'role': 'BAT', 'dna': 'ENFORCER', 'hand': 'RHB', 'opt': [3,4,5,6], 'bat_flat': 82, 'bowl_flat': 50},
        {'id': 'rcb_p4', 'name': 'Glenn Maxwell', 'role': 'AR', 'dna': 'BASHER', 'hand': 'RHB', 'opt': [1,2,3,4], 'bat_flat': 86, 'bowl_flat': 76},
        {'id': 'rcb_p5', 'name': 'Cameron Green', 'role': 'AR', 'dna': 'ENFORCER', 'hand': 'RHB', 'opt': [3,4,5,6], 'bat_flat': 82, 'bowl_flat': 78},
        {'id': 'rcb_p6', 'name': 'Dinesh Karthik', 'role': 'WK', 'dna': 'FINISHER', 'hand': 'RHB', 'opt': [4,5,6,7], 'bat_flat': 82, 'bowl_flat': 50},
        {'id': 'rcb_p7', 'name': 'Mahipal Lomror', 'role': 'BAT', 'dna': 'ENFORCER', 'hand': 'LHB', 'opt': [3,4,5,6], 'bat_flat': 76, 'bowl_flat': 50},
        {'id': 'rcb_p8', 'name': 'Karn Sharma', 'role': 'BOWL', 'dna': 'STRIKE_SPIN', 'hand': 'RHP', 'opt': [8,9,10,11], 'bat_flat': 55, 'bowl_flat': 76},
        {'id': 'rcb_p9', 'name': 'Mohammed Siraj', 'role': 'BOWL', 'dna': 'NEW_BALL', 'hand': 'RHP', 'opt': [8,9,10,11], 'bat_flat': 50, 'bowl_flat': 82},
        {'id': 'rcb_p10', 'name': 'Yash Dayal', 'role': 'BOWL', 'dna': 'NEW_BALL', 'hand': 'LHP', 'opt': [8,9,10,11], 'bat_flat': 50, 'bowl_flat': 78},
        {'id': 'rcb_p11', 'name': 'Lockie Ferguson', 'role': 'BOWL', 'dna': 'ENFORCER_PACE', 'hand': 'RHP', 'opt': [8,9,10,11], 'bat_flat': 50, 'bowl_flat': 82},
      ];

      Map<String, String> miBowling = {'1': 'mi_p10', '2': 'mi_p8', '3': 'mi_p10', '4': 'mi_p8', '5': 'mi_p11', '6': 'mi_p5', '7': 'mi_p9', '8': 'mi_p5', '9': 'mi_p9', '10': 'mi_p7', '11': 'mi_p9', '12': 'mi_p7', '13': 'mi_p9', '14': 'mi_p5', '15': 'mi_p11', '16': 'mi_p8', '17': 'mi_p11', '18': 'mi_p10', '19': 'mi_p8', '20': 'mi_p10'};
      Map<String, String> rcbBowling = {'1': 'rcb_p9', '2': 'rcb_p11', '3': 'rcb_p9', '4': 'rcb_p11', '5': 'rcb_p10', '6': 'rcb_p5', '7': 'rcb_p4', '8': 'rcb_p5', '9': 'rcb_p4', '10': 'rcb_p8', '11': 'rcb_p4', '12': 'rcb_p8', '13': 'rcb_p4', '14': 'rcb_p10', '15': 'rcb_p11', '16': 'rcb_p9', '17': 'rcb_p10', '18': 'rcb_p11', '19': 'rcb_p10', '20': 'rcb_p9'};

      if (!miCheck.exists || forceReset) await FirebaseFirestore.instance.collection('lineups').doc('mi').set({'playingXI': mockMI, 'bowling_card': miBowling});
      if (!rcbCheck.exists || forceReset) await FirebaseFirestore.instance.collection('lineups').doc('rcb').set({'playingXI': mockRCB, 'bowling_card': rcbBowling});
    } catch (e) { print("Seeding note: $e"); }
  }

  // Tactical Pre-Match Scanner
  Map<String, dynamic> _runTacticalAudit(List<dynamic> playingXI, Map<String, dynamic> bowlingCard) {
    int teamBatBonus = 0;
    int teamBowlBonus = 0;
    List<String> auditLogs = [];

    // 1. Anchor Overload
    int anchorCount = playingXI.where((p) => p['dna'] == 'ANCHOR').length;
    if (anchorCount >= 3) {
      teamBatBonus -= 5;
      auditLogs.add("🚨 Anchor Overload (-5 Batting): Too many defensive players.");
    }

    // 2. The Mirror Trick (L/R Combo in Top 5)
    bool hasLHB = false; bool hasRHB = false;
    for (int i = 0; i < 5 && i < playingXI.length; i++) {
      if (playingXI[i]['hand'] == 'LHB') hasLHB = true;
      if (playingXI[i]['hand'] == 'RHB') hasRHB = true;
    }
    if (hasLHB && hasRHB) {
      teamBatBonus += 4;
      auditLogs.add("✅ L/R Synergy (+4 Batting): Top 5 has mixed handedness.");
    }

    // 3. Deep Shield (#8 Batter check)
    if (playingXI.length >= 8) {
      String dna8 = playingXI[7]['dna'] ?? 'TAILENDER';
      if (dna8 != 'TAILENDER' && dna8 != 'NEW_BALL' && dna8 != 'DEATH_SPEC') {
        teamBatBonus += 3;
        auditLogs.add("🛡️ Deep Shield (+3 Batting): Strong #8 gives top order freedom.");
      }
    }

    // 4. Attack Diversity (Bowlers actually used)
    Set<String> usedBowlerDnas = {};
    bowlingCard.forEach((over, id) {
      var bowler = playingXI.firstWhere((p) => p['id'] == id, orElse: () => null);
      if (bowler != null) usedBowlerDnas.add(bowler['dna'] ?? 'UNKNOWN');
    });
    if (usedBowlerDnas.length >= 3) {
      teamBowlBonus += 4;
      auditLogs.add("🎯 Attack Diversity (+4 Bowling): Using ${usedBowlerDnas.length} different bowler types.");
    }

    return {'batBonus': teamBatBonus, 'bowlBonus': teamBowlBonus, 'logs': auditLogs};
  }

  Map<String, dynamic> _simulateInnings(List<dynamic> battingOrder, Map<String, dynamic> bowlingCard, List<dynamic> opposingXI, int teamBatBonus, int oppBowlBonus, {int? targetScore}) {
    int runs = 0; int wickets = 0; int balls = 0;
    int strikerIndex = 0; int nonStrikerIndex = 1; int nextBatterIndex = 2;
    String pitchType = 'flat'; 

    // V3.3 Psychology & Umpire Trackers
    Map<String, int> ballsFaced = {};
    Map<String, int> batterRuns = {}; // Tracks runs for the Nervous 90s
    int powerplayWickets = 0;
    bool survivalVetoActive = false;

    // ⚖️ THE UMPIRE: "Clumsy Superhero" (1-in-8 Disaster)
    // Elite players (80+) have a 12.5% chance of having a terrible day.
    Map<String, bool> clumsyDay = {};
    for (var p in battingOrder) {
      if ((int.tryParse(p['bat_$pitchType']?.toString() ?? '55') ?? 55) >= 85) {
        clumsyDay[p['id']] = Random().nextInt(8) == 0; 
      }
    }
    for (var p in opposingXI) {
      if ((int.tryParse(p['bowl_$pitchType']?.toString() ?? '65') ?? 65) >= 80) {
        clumsyDay[p['id']] = Random().nextInt(8) == 0;
      }
    }

    for (int over = 1; over <= 20; over++) {
      if (wickets >= 10 || (targetScore != null && runs >= targetScore)) break;

      String? bowlerId = bowlingCard[over.toString()];
      if (bowlerId == null) continue;
      
      var bowlerData = opposingXI.firstWhere((player) => player['id'] == bowlerId, orElse: () => <String, dynamic>{});
      int baseBowlStat = int.tryParse(bowlerData['bowl_$pitchType']?.toString() ?? '65') ?? 65;
      
      // Apply Umpire Clumsy Penalty to Bowler
      if (clumsyDay[bowlerId] == true) baseBowlStat -= 15;
      
      int bowlStat = baseBowlStat + oppBowlBonus;

      for (int ball = 1; ball <= 6; ball++) {
        if (wickets >= 10 || (targetScore != null && runs >= targetScore)) break;
        if (strikerIndex >= battingOrder.length) break; 

        var strikerData = battingOrder[strikerIndex];
        String strikerId = strikerData['id'];
        
        ballsFaced[strikerId] = (ballsFaced[strikerId] ?? 0) + 1;
        int currentRuns = batterRuns[strikerId] ?? 0;

        int baseBatStat = int.tryParse(strikerData['bat_$pitchType']?.toString() ?? '55') ?? 55;
        
        // Apply Umpire Clumsy Penalty to Batter
        if (clumsyDay[strikerId] == true) baseBatStat -= 15;

        // Positional Penalty
        double outOfPositionPenalty = 1.0;
        List<dynamic> opt = strikerData['opt'] ?? [1,2,3,4,5,6,7,8,9,10,11];
        if (!opt.contains(strikerIndex + 1)) outOfPositionPenalty = 0.8;

        int batStat = ((baseBatStat * outOfPositionPenalty) + teamBatBonus).toInt();

        // 🧠 PSYCHOLOGY RULE 1: FLOW STATE
        if (ballsFaced[strikerId]! >= 30) {
          batStat += 10; 
        }

        int rawGap = batStat - bowlStat;
        int skillGap = rawGap ~/ 3; 
        if (skillGap > 8) skillGap = 8; 
        if (skillGap < -8) skillGap = -8; 

        double wicketChance = 5.0 - (skillGap * 0.3);
        if (wicketChance < 1.5) wicketChance = 1.5; 
        if (wicketChance > 11.0) wicketChance = 11.0; 

        // 🧠 PSYCHOLOGY RULE 2: THE VULNERABILITY WINDOW
        if (ballsFaced[strikerId]! <= 4) {
          wicketChance *= 1.8; 
        }

        // ⚖️ UMPIRE RULE: THE NERVOUS 90s (Shaky hands, higher edge chance)
        bool nervous90s = (currentRuns >= 90 && currentRuns < 100);
        if (nervous90s) {
          wicketChance *= 1.5; 
        }

        int wicketRoll = Random().nextInt(1000) + 1;

        if (wicketRoll <= (wicketChance * 10)) {
          wickets++;
          if (over <= 6) powerplayWickets++;
          if (powerplayWickets >= 3) survivalVetoActive = true;
          strikerIndex = nextBatterIndex; 
          nextBatterIndex++;
        } else {
          int runRoll = Random().nextInt(100) + 1;
          int finalScore = runRoll + skillGap;
          int runsOnBall = 0;

          // 🧠 PSYCHOLOGY RULE 3: THE SURVIVAL VETO (Panic Mode)
          if (survivalVetoActive && strikerData['dna'] != 'ANCHOR') {
             if (finalScore > 78) finalScore = 60; // Forced to block/single
             if (runRoll >= 98) runRoll = 50; 
          }

          // ⚖️ UMPIRE RULE: THE NERVOUS 90s (Cautious play)
          if (nervous90s) {
             if (finalScore > 86) finalScore = 70; // Cap boundaries to singles/doubles
             if (runRoll >= 98) runRoll = 50; // Cancel lucky sixes
          }

          // Score calculation
          if (runRoll >= 98) {
            runsOnBall = 6;
          } else if (runRoll <= 6) runsOnBall = 0; // Dot
          else if (finalScore <= 45) runsOnBall = 0; // Dot
          else if (finalScore <= 78) {
            runsOnBall = 1;
            int temp = strikerIndex; strikerIndex = nonStrikerIndex; nonStrikerIndex = temp;
          } 
          else if (finalScore <= 86) runsOnBall = 2;
          else if (finalScore <= 95) runsOnBall = 4;
          else runsOnBall = 6;

          runs += runsOnBall;
          batterRuns[strikerId] = currentRuns + runsOnBall; // Update individual score
        }
        balls++;
      }
      int temp = strikerIndex; strikerIndex = nonStrikerIndex; nonStrikerIndex = temp;
    }
    
    int completedOvers = balls ~/ 6; 
    int extraBalls = balls % 6;
    return {'runs': runs, 'wickets': wickets, 'overs': completedOvers + (extraBalls / 10.0)};
  }

  Future<void> _runFullMatch() async {
    if (team1 == team2) {
      setState(() => matchLog = "⚠️ Teams must be different!");
      return;
    }
    setState(() { isSimulating = true; matchLog = "Running Tactical Scanner..."; innings1Result = null; innings2Result = null; finalResultString = ""; });

    try {
      var t1Doc = await FirebaseFirestore.instance.collection('lineups').doc(team1).get();
      var t2Doc = await FirebaseFirestore.instance.collection('lineups').doc(team2).get();
      
      if (!t1Doc.exists || !t2Doc.exists || !(t1Doc.data()!['playingXI'][0] as Map).containsKey('dna')) {
        await _autoSeedLineupsIfEmpty(forceReset: true);
        t1Doc = await FirebaseFirestore.instance.collection('lineups').doc(team1).get();
        t2Doc = await FirebaseFirestore.instance.collection('lineups').doc(team2).get();
      }

      // Pre-Match Oracle Audits
      var t1Audit = _runTacticalAudit(t1Doc.data()!['playingXI'], t1Doc.data()!['bowling_card']);
      var t2Audit = _runTacticalAudit(t2Doc.data()!['playingXI'], t2Doc.data()!['bowling_card']);

      String combinedLogs = "=== TACTICAL AUDIT ===\n[${teamDisplayNames[team1]}]\n${t1Audit['logs'].join('\n')}\n\n[${teamDisplayNames[team2]}]\n${t2Audit['logs'].join('\n')}\n===================\n";

      // Innings 1
      Map<String, dynamic> firstInnings = _simulateInnings(
        t1Doc.data()!['playingXI'], t2Doc.data()!['bowling_card'], t2Doc.data()!['playingXI'], 
        t1Audit['batBonus'], t2Audit['bowlBonus']
      );
      
      int target = firstInnings['runs'] + 1;
      
      // Innings 2
      Map<String, dynamic> secondInnings = _simulateInnings(
        t2Doc.data()!['playingXI'], t1Doc.data()!['bowling_card'], t1Doc.data()!['playingXI'], 
        t2Audit['batBonus'], t1Audit['bowlBonus'], targetScore: target
      );

      String resultText = "";
      if (secondInnings['runs'] >= target) {
        resultText = "🏆 ${teamDisplayNames[team2]} won by ${10 - (secondInnings['wickets'] as int)} wickets!";
      } else if (secondInnings['runs'] == firstInnings['runs']) resultText = "🤝 Match Tied!";
      else resultText = "🏆 ${teamDisplayNames[team1]} won by ${firstInnings['runs'] - (secondInnings['runs'] as int)} runs!";

      setState(() {
        innings1Result = firstInnings; 
        innings2Result = secondInnings; 
        finalResultString = resultText;
        matchLog = combinedLogs; 
        isSimulating = false;
      });
    } catch (e) {
      setState(() { matchLog = "Simulation error: $e"; isSimulating = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('V3.3 Tactical Simulator', style: TextStyle(fontWeight: FontWeight.bold)),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.amber),
            tooltip: 'Force Upgrade to V3.3 Data',
            onPressed: () async {
              await _autoSeedLineupsIfEmpty(forceReset: true);
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('V3.3 Rules Injected!'), backgroundColor: Colors.green));
            },
          )
        ],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: team1, decoration: InputDecoration(filled: true, fillColor: const Color(0xFF1E1E1E), border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none)), dropdownColor: Colors.grey[900],
                      items: teamDisplayNames.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                      onChanged: (value) => setState(() => team1 = value!),
                    ),
                  ),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('VS', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey, fontSize: 20))),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: team2, decoration: InputDecoration(filled: true, fillColor: const Color(0xFF1E1E1E), border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none)), dropdownColor: Colors.grey[900],
                      items: teamDisplayNames.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                      onChanged: (value) => setState(() => team2 = value!),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 40),
              if (innings1Result != null && innings2Result != null) ...[
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(color: const Color(0xFF1E1E1E), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey, width: 1)),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(teamDisplayNames[team1]!, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.blueAccent)),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text('${innings1Result!['runs']}/${innings1Result!['wickets']}', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold)), Text('(${innings1Result!['overs']} Ov)', style: const TextStyle(color: Colors.grey))])
                        ],
                      ),
                      const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Divider(color: Colors.grey)),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(teamDisplayNames[team2]!, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.redAccent)),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text('${innings2Result!['runs']}/${innings2Result!['wickets']}', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold)), Text('(${innings2Result!['overs']} Ov)', style: const TextStyle(color: Colors.grey))])
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 16), decoration: BoxDecoration(color: Colors.amber.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.amber, width: 2)),
                  child: Center(child: Text(finalResultString, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.amber))),
                ),
                const SizedBox(height: 20),
              ],
              // THE TACTICAL AUDIT LOG
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(8)),
                child: Text(matchLog, style: TextStyle(color: isSimulating ? Colors.amber : Colors.lightGreenAccent, fontFamily: 'monospace', height: 1.4)),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.amber, padding: const EdgeInsets.symmetric(vertical: 20), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                onPressed: isSimulating ? null : _runFullMatch,
                child: isSimulating ? const CircularProgressIndicator(color: Colors.black) : const Text('🚀 RUN AUDIT & SIMULATE', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}