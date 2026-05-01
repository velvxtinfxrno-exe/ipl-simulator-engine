import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';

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
        appBarTheme: const AppBarTheme(color: Color(0xFF1E1E1E)),
      ),
      home: const MainNavigator(), // 👈 We now launch into the Navigator!
    );
  }
}

// -------------------------------------------------------------
// 🧭 THE MAIN NAVIGATOR (Handles the Bottom Tabs)
// -------------------------------------------------------------
class MainNavigator extends StatefulWidget {
  const MainNavigator({super.key});

  @override
  State<MainNavigator> createState() => _MainNavigatorState();
}

class _MainNavigatorState extends State<MainNavigator> {
  int _currentIndex = 0;

  final List<Widget> _screens = [
    const DraftRoomScreen(), // Tab 0
    const MyFranchiseScreen(), // Tab 1
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _screens[_currentIndex],
      bottomNavigationBar: BottomNavigationBar(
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
          BottomNavigationBarItem(icon: Icon(Icons.person_add), label: 'Draft Room'),
          BottomNavigationBarItem(icon: Icon(Icons.shield), label: 'My Franchise'),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// 🏢 TAB 1: THE DRAFT ROOM (Your existing code, safely tucked here)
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
    'dc': 'Delhi Capitals', 'pbks': 'Punjab Kings', 'lsg': 'Lucknow Super Giants',
    'gt': 'Gujarat Titans', 'tbd': 'Free Agent (TBD)'
  };

  Color _getRoleColor(String role) {
    String upperRole = role.toUpperCase();
    if (upperRole.contains('AR')) return Colors.purpleAccent; // Added AR first!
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('✅ Drafted to ${teamId.toUpperCase()}!'), backgroundColor: Colors.green, duration: const Duration(seconds: 1)),
        );
      }
    } catch (e) { print("Error: $e"); }
  }

  void _showDraftDialog(BuildContext context, Map<String, dynamic> player, String playerId) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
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
      appBar: AppBar(title: const Text('🏆 Draft Room', style: TextStyle(fontWeight: FontWeight.bold)), elevation: 0),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              onChanged: (value) => setState(() => searchQuery = value.toLowerCase()),
              decoration: InputDecoration(
                hintText: 'Search Free Agents...', prefixIcon: const Icon(Icons.search, color: Colors.amber),
                filled: true, fillColor: Colors.grey[900], border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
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
// 🛡️ TAB 2: MY FRANCHISE (The Brand New Screen!)
// -------------------------------------------------------------
class MyFranchiseScreen extends StatefulWidget {
  const MyFranchiseScreen({super.key});
  @override
  State<MyFranchiseScreen> createState() => _MyFranchiseScreenState();
}

class _MyFranchiseScreenState extends State<MyFranchiseScreen> {
  String selectedTeam = 'mi'; // Default selected team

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
      appBar: AppBar(title: const Text('🛡️ My Franchise', style: TextStyle(fontWeight: FontWeight.bold)), elevation: 0),
      body: Column(
        children: [
          // 🎛️ THE TEAM SELECTOR DROPDOWN
          Container(
            padding: const EdgeInsets.all(16.0),
            color: const Color(0xFF1E1E1E),
            child: DropdownButtonFormField<String>(
              value: selectedTeam,
              decoration: InputDecoration(
                filled: true, fillColor: Colors.grey[900],
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
              dropdownColor: Colors.grey[900],
              items: iplTeams.entries.map((entry) {
                return DropdownMenuItem(
                  value: entry.key,
                  child: Text(entry.value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                );
              }).toList(),
              onChanged: (value) {
                setState(() { selectedTeam = value!; });
              },
            ),
          ),
          
          // 📜 THE FILTERED ROSTER LIST
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              // 🚀 THE MAGIC: We only ask Firebase for players on the selected team!
              stream: FirebaseFirestore.instance.collection('players').where('team_id', isEqualTo: selectedTeam).snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: Colors.amber));
                
                var teamPlayers = snapshot.data?.docs ?? [];
                
                if (teamPlayers.isEmpty) {
                  return const Center(child: Text('No players drafted to this team yet.\nGo to the Draft Room!', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)));
                }

                // Sort by internal score so the best players are at the top!
                teamPlayers.sort((a, b) {
                  int scoreA = int.tryParse((a.data() as Map)['Internal Score']?.toString() ?? (a.data() as Map)['internal_score']?.toString() ?? '0') ?? 0;
                  int scoreB = int.tryParse((b.data() as Map)['Internal Score']?.toString() ?? (b.data() as Map)['internal_score']?.toString() ?? '0') ?? 0;
                  return scoreB.compareTo(scoreA); 
                });

                return ListView.builder(
                  itemCount: teamPlayers.length,
                  itemBuilder: (context, index) {
                    var data = teamPlayers[index].data() as Map<String, dynamic>;
                    String role = data['role'] ?? data['Role'] ?? 'N/A';
                    
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      color: const Color(0xFF2A3A4A),
                      child: ListTile(
                        leading: CircleAvatar(backgroundColor: _getRoleColor(role), child: Text(role.length >= 2 ? role.substring(0, 2).toUpperCase() : role, style: const TextStyle(color: Colors.white, fontSize: 12))),
                        title: Text(data['name'] ?? 'Unknown', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        subtitle: Text(role.toUpperCase(), style: TextStyle(color: Colors.grey[400])),
                        trailing: Text(data['Internal Score']?.toString() ?? data['internal_score']?.toString() ?? '0', style: const TextStyle(color: Colors.amber, fontSize: 20, fontWeight: FontWeight.bold)),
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