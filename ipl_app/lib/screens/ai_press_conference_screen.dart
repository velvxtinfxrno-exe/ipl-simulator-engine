import 'package:flutter/material.dart';
import 'package:google_generative_ai/google_generative_ai.dart';

class AIPressConferenceScreen extends StatefulWidget {
  final String matchSummary;

  const AIPressConferenceScreen({super.key, required this.matchSummary});

  @override
  State<AIPressConferenceScreen> createState() => _AIPressConferenceScreenState();
}

class _AIPressConferenceScreenState extends State<AIPressConferenceScreen> {
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _chatController = TextEditingController();
  
  bool _isLoading = false;
  String _matchReport = "Enter your Gemini API key and tap 'CONNECT' to generate the Match Report and open the Press Conference.";
  
  ChatSession? _chatSession;
  final List<Map<String, String>> _chatHistory = [];
  bool _isChatLoading = false;

  Future<void> _initializeAIEngine() async {
    final apiKey = _apiKeyController.text.trim();
    if (apiKey.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a Gemini API Key!')));
      return;
    }

    setState(() => _isLoading = true);
    
    try {
      // Initialize the Gemini 1.5 Flash model
      final model = GenerativeModel(model: 'gemini-1.5-flash', apiKey: apiKey);
      
      // 1. Generate the Epic Match Report
      final reportPrompt = "Act as a legendary cricket commentator (like Harsha Bhogle). Write a thrilling, dramatic 2-paragraph post-match news report for this match:\n${widget.matchSummary}";
      final response = await model.generateContent([Content.text(reportPrompt)]);
      
      // 2. Setup the Press Conference Chat
      _chatSession = model.startChat(history: [
        Content.text("You are an aggressive sports journalist. I am the captain of the winning team. The match data is: ${widget.matchSummary}. Ask me a tough, tactical question about the match. Just ask the question, do not include any other text."),
        Content.model([TextPart("Congratulations on the win, Captain. Given the pitch conditions and the way the match played out, what was the biggest tactical risk you took today?")])
      ]);

      setState(() {
        _matchReport = response.text ?? "Failed to generate report.";
        _chatHistory.clear();
        _chatHistory.add({
          "role": "journalist", 
          "text": "Congratulations on the win, Captain. Given the pitch conditions and the way the match played out, what was the biggest tactical risk you took today?"
        });
      });

    } catch (e) {
      setState(() => _matchReport = "Error: $e");
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _sendReply() async {
    if (_chatSession == null) return;
    final message = _chatController.text.trim();
    if (message.isEmpty) return;

    setState(() {
      _chatHistory.add({"role": "captain", "text": message});
      _chatController.clear();
      _isChatLoading = true;
    });

    try {
      // Force the AI to stay in character as a journalist
      final prompt = "$message\n\n(Respond as the journalist. Briefly acknowledge my answer, then ask another challenging tactical question about the match.)";
      final response = await _chatSession!.sendMessage(Content.text(prompt));
      setState(() {
        _chatHistory.add({"role": "journalist", "text": response.text ?? ""});
      });
    } catch (e) {
      setState(() {
        _chatHistory.add({"role": "system", "text": "Error: $e"});
      });
    } finally {
      setState(() => _isChatLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        title: const Text('🎙️ Press Conference Room'),
        backgroundColor: const Color(0xFF1E1E1E),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // API Key Input Row
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _apiKeyController,
                    obscureText: true,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'Gemini API Key',
                      labelStyle: const TextStyle(color: Colors.amber),
                      filled: true,
                      fillColor: const Color(0xFF1E1E1E),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.amber,
                    padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                  ),
                  onPressed: _isLoading ? null : _initializeAIEngine,
                  child: _isLoading 
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2))
                    : const Text('CONNECT', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 20),

            Expanded(
              child: DefaultTabController(
                length: 2,
                child: Column(
                  children: [
                    const TabBar(
                      labelColor: Colors.amber,
                      unselectedLabelColor: Colors.grey,
                      indicatorColor: Colors.amber,
                      tabs: [
                        Tab(icon: Icon(Icons.article), text: "AI Match Report"),
                        Tab(icon: Icon(Icons.mic), text: "Live Press Conference"),
                      ],
                    ),
                    const SizedBox(height: 15),
                    Expanded(
                      child: TabBarView(
                        children: [
                          // Tab 1: Match Report
                          SingleChildScrollView(
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(color: const Color(0xFF1E1E1E), borderRadius: BorderRadius.circular(10)),
                              child: Text(
                                _matchReport,
                                style: const TextStyle(color: Colors.white70, fontSize: 16, height: 1.5, fontStyle: FontStyle.italic),
                              ),
                            ),
                          ),
                          
                          // Tab 2: Interactive Chat
                          Column(
                            children: [
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(color: const Color(0xFF1E1E1E), borderRadius: BorderRadius.circular(10)),
                                  child: ListView.builder(
                                    itemCount: _chatHistory.length,
                                    itemBuilder: (context, index) {
                                      final msg = _chatHistory[index];
                                      final isJournalist = msg["role"] == "journalist";
                                      return Align(
                                        alignment: isJournalist ? Alignment.centerLeft : Alignment.centerRight,
                                        child: Container(
                                          margin: const EdgeInsets.symmetric(vertical: 6),
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: isJournalist ? Colors.blueGrey[800] : Colors.green[800],
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            msg["text"]!,
                                            style: const TextStyle(color: Colors.white, fontSize: 14),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              if (_isChatLoading) const LinearProgressIndicator(color: Colors.amber),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _chatController,
                                      style: const TextStyle(color: Colors.white),
                                      decoration: InputDecoration(
                                        hintText: 'Answer the journalist...',
                                        hintStyle: const TextStyle(color: Colors.grey),
                                        filled: true,
                                        fillColor: const Color(0xFF1E1E1E),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    icon: const Icon(Icons.send, color: Colors.amber),
                                    onPressed: _isChatLoading ? null : _sendReply,
                                  )
                                ],
                              )
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}