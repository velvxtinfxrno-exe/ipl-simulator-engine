/// Where rooms live. [FirestoreRooms] is the real one; [MemoryRooms] lets tests
/// (and several simulated players) share rooms without a network.
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'room.dart';

abstract class RoomBackend {
  /// This device's player id (an anonymous Firebase sign-in for the real backend).
  Future<String> signIn();

  /// Saves a new room; fails if the code is taken.
  Future<void> create(Room room);

  /// The room as it changes; null if it does not exist.
  Stream<Room?> watch(String code);

  /// Reads the room, applies [change] and saves it, all as one transaction.
  /// Throws [RoomError] when [change] refuses the move.
  Future<Room> update(String code, Room Function(Room) change);
}

class FirestoreRooms implements RoomBackend {
  FirestoreRooms([FirebaseFirestore? db, FirebaseAuth? auth])
      : _db = db ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  DocumentReference<Map<String, dynamic>> _doc(String code) => _db.collection('rooms').doc(code);

  @override
  Future<String> signIn() async {
    final user = _auth.currentUser ?? (await _auth.signInAnonymously()).user!;
    return user.uid;
  }

  @override
  Future<void> create(Room room) => _db.runTransaction((tx) async {
        final snap = await tx.get(_doc(room.code));
        if (snap.exists) throw RoomError('Room code taken, try again.');
        tx.set(_doc(room.code), {...room.toMap(), 'createdAt': FieldValue.serverTimestamp()});
      });

  @override
  Stream<Room?> watch(String code) =>
      _doc(code).snapshots().map((s) => s.exists ? Room.fromMap(s.data()!) : null);

  @override
  Future<Room> update(String code, Room Function(Room) change) => _db.runTransaction((tx) async {
        final snap = await tx.get(_doc(code));
        if (!snap.exists) throw RoomError('Room $code not found.');
        final next = change(Room.fromMap(snap.data()!));
        tx.set(_doc(code), {...next.toMap(), 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
        return next;
      });
}

/// Rooms kept in memory. Every [update] is applied in order, like a transaction.
class MemoryRooms implements RoomBackend {
  MemoryRooms([this._uid = 'local']);

  /// Another player's view of the same rooms.
  MemoryRooms asPlayer(String uid) => MemoryRooms._shared(uid, _rooms, _streams);
  MemoryRooms._shared(this._uid, this._rooms, this._streams);

  final String _uid;
  Map<String, Room> _rooms = {};
  Map<String, StreamController<Room?>> _streams = {};

  StreamController<Room?> _stream(String code) =>
      _streams.putIfAbsent(code, () => StreamController<Room?>.broadcast());

  @override
  Future<String> signIn() async => _uid;

  @override
  Future<void> create(Room room) async {
    if (_rooms.containsKey(room.code)) throw RoomError('Room code taken, try again.');
    _rooms[room.code] = room;
    _stream(room.code).add(room);
  }

  @override
  Stream<Room?> watch(String code) async* {
    yield _rooms[code];
    yield* _stream(code).stream;
  }

  @override
  Future<Room> update(String code, Room Function(Room) change) async {
    final room = _rooms[code];
    if (room == null) throw RoomError('Room $code not found.');
    final next = change(room);
    _rooms[code] = next;
    _stream(code).add(next);
    return next;
  }

  Room? peek(String code) => _rooms[code];
}
