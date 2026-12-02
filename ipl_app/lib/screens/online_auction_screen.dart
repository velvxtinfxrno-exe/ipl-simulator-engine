import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../auction/auction_engine.dart';
import '../engine/engine.dart';
import '../online/lobby.dart';
import '../online/online_auction.dart';
import '../online/room.dart';
import '../online/room_backend.dart';
import 'auction_screen.dart';

const _bg = Color(0xFF0E1116);
const _card = Color(0xFF171B22);
const _line = Color(0xFF262C36);
const _gold = Color(0xFFFFC23D);
const _muted = Color(0xFF8B95A5);

/// Online auction with friends: create or join a room, then bid live.
class OnlineAuctionScreen extends StatefulWidget {
  const OnlineAuctionScreen({super.key, required this.players, this.backend});
  final List<Cricketer> players;
  final RoomBackend? backend; // tests pass MemoryRooms; the app uses Firestore

  @override
  State<OnlineAuctionScreen> createState() => _OnlineAuctionScreenState();
}

class _OnlineAuctionScreenState extends State<OnlineAuctionScreen> {
  late final RoomBackend _backend = widget.backend ?? FirestoreRooms();
  final _name = TextEditingController();
  final _codeIn = TextEditingController();
  String? _uid;
  String _team = 'csk';
  String? _error;
  bool _busy = false;
  OnlineAuction? _room;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _backend.signIn().then((u) => setState(() => _uid = u)).catchError((Object e) {
      setState(() => _error = 'Could not sign in: $e\n\n'
          'If this mentions "configuration-not-found" or "operation-not-allowed", open the Firebase '
          'console, go to Authentication, press Get started and enable the Anonymous sign-in provider.');
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _room?.dispose();
    _name.dispose();
    _codeIn.dispose();
    super.dispose();
  }

  void _open(String code) {
    final room = OnlineAuction(backend: _backend, uid: _uid!, code: code, pool: widget.players);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) => room.advance(0.1));
    setState(() => _room = room);
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await job();
    } catch (e) {
      setState(() => _error = e is RoomError ? e.message : '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() => _run(() async {
        final code = await createRoom(_backend, _uid!, _name.text, _team, widget.players);
        _open(code);
      });

  Future<void> _join() => _run(() async {
        final code = _codeIn.text.trim().toUpperCase();
        await joinRoom(_backend, code, _uid!, _name.text, _team);
        _open(code);
      });

  void _leave() {
    final r = _room;
    if (r != null && r.room?.status == RoomStatus.lobby) {
      // Free the seat; if that fails the host simply sees an empty-handed player.
      _backend.update(r.code, (x) => x.leave(_uid!)).then((_) {}, onError: (Object _) {});
    }
    _timer?.cancel();
    r?.dispose();
    setState(() => _room = null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        title: const Text('Online auction'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (_room != null) {
              _leave();
            } else {
              Navigator.of(context).maybePop();
            }
          },
        ),
      ),
      body: SafeArea(
        child: _room == null
            ? _entry()
            : AnimatedBuilder(
                animation: _room!,
                builder: (context, _) {
                  final r = _room!;
                  if (r.error != null && r.room == null) return Center(child: Text(r.error!));
                  if (!r.loaded) return const Center(child: CircularProgressIndicator(color: _gold));
                  return switch (r.room!.status) {
                    RoomStatus.lobby => _lobby(r),
                    RoomStatus.live => LiveRoom(c: r, onRestart: _leave),
                    RoomStatus.finished => AuctionSummary(c: r, onRestart: _leave),
                  };
                },
              ),
      ),
    );
  }

  // ---- create or join --------------------------------------------------------

  Widget _entry() {
    if (_uid == null && _error == null) return const Center(child: CircularProgressIndicator(color: _gold));
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(padding: const EdgeInsets.all(20), children: [
          if (_error != null) _errorBox(_error!),
          if (_uid != null) ...[
            const Text('Your name', style: TextStyle(color: _muted)),
            const SizedBox(height: 6),
            TextField(key: const Key('name'), controller: _name, decoration: _box('e.g. Vishaak')),
            const SizedBox(height: 18),
            const Text('Your team', style: TextStyle(color: _muted)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in franchises)
                ChoiceChip(
                  key: Key('team-${f.id}'),
                  label: Text(f.short),
                  selected: _team == f.id,
                  selectedColor: f.color,
                  onSelected: (_) => setState(() => _team = f.id),
                ),
            ]),
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('create'),
              style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 16)),
              onPressed: _busy ? null : _create,
              child: const Text('CREATE A ROOM', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 28),
            const Text('Or join a friend\'s room', style: TextStyle(color: _muted)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: TextField(
                  key: const Key('code'),
                  controller: _codeIn,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [LengthLimitingTextInputFormatter(5)],
                  decoration: _box('Room code'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                key: const Key('join'),
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 22)),
                onPressed: _busy ? null : _join,
                child: const Text('JOIN'),
              ),
            ]),
            const SizedBox(height: 24),
            const Text(
              'Empty seats are played by AI teams. The room creator\'s device runs the auction, '
              'so keep it open until the end.',
              style: TextStyle(color: _muted, height: 1.4),
            ),
          ],
        ]),
      ),
    );
  }

  InputDecoration _box(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: _card,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      );

  Widget _errorBox(String text) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
        child: Text(text, key: const Key('error')),
      );

  // ---- lobby -------------------------------------------------------------------

  Widget _lobby(OnlineAuction r) {
    final room = r.room!;
    final mine = room.teamOf(_uid!);
    final humans = room.seats.values.whereType<Seat>().length;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(padding: const EdgeInsets.all(20), children: [
          if (_error != null) _errorBox(_error!),
          const Text('ROOM CODE', style: TextStyle(color: _muted, letterSpacing: 2, fontSize: 12)),
          Row(children: [
            Text(room.code, key: const Key('room-code'),
                style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900, letterSpacing: 6, color: _gold)),
            IconButton(
              tooltip: 'Copy code',
              icon: const Icon(Icons.copy),
              onPressed: () => Clipboard.setData(ClipboardData(text: room.code)),
            ),
          ]),
          Text('Share this code. $humans of 10 seats taken by people; the rest will be AI.',
              style: const TextStyle(color: _muted)),
          const SizedBox(height: 18),
          for (final f in franchises)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(12), border: Border.all(color: _line)),
              child: ListTile(
                leading: CircleAvatar(backgroundColor: f.color, child: Text(f.short, style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w900))),
                title: Text(f.name),
                subtitle: Text(
                  room.seats[f.id] == null
                      ? 'AI'
                      : '${room.seats[f.id]!.name}${room.seats[f.id]!.uid == room.hostUid ? ' (host)' : ''}${f.id == mine ? ' — you' : ''}',
                  style: TextStyle(color: room.seats[f.id] == null ? _muted : Colors.white),
                ),
                trailing: room.seats[f.id] == null && _uid != room.hostUid
                    ? TextButton(
                        onPressed: () => _run(() async {
                          await joinRoom(_backend, room.code, _uid!, room.seats[mine]?.name ?? _name.text, f.id);
                        }),
                        child: const Text('Sit here'),
                      )
                    : null,
              ),
            ),
          const SizedBox(height: 12),
          if (_uid == room.hostUid)
            FilledButton(
              key: const Key('start'),
              style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 16)),
              onPressed: _busy ? null : () => _run(() => _backend.update(room.code, (x) => x.start(_uid!))),
              child: const Text('START THE AUCTION', style: TextStyle(fontWeight: FontWeight.w800)),
            )
          else
            const Center(child: Text('Waiting for the host to start…', style: TextStyle(color: _muted))),
        ]),
      ),
    );
  }
}
