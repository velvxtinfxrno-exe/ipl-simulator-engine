import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ipl_app/online/room.dart';
import 'package:ipl_app/online/room_backend.dart';
import 'package:ipl_app/screens/auction_screen.dart';
import 'package:ipl_app/screens/online_auction_screen.dart';

import '../engine/helpers.dart';

void main() {
  Future<void> setUp(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(500, 2400);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(MaterialApp(theme: ThemeData.dark(), home: home));
    await tester.pump();
  }

  Future<void> tearDown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  }

  testWidgets('the Auction tab offers online play', (tester) async {
    await setUp(tester, AuctionScreen(players: allPlayers, backend: MemoryRooms('me')));
    await tester.tap(find.byKey(const Key('play-online')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const Key('create')), findsOneWidget);
    await tearDown(tester);
  });

  testWidgets('host creates a room, a friend joins it, the host starts the auction', (tester) async {
    final rooms = MemoryRooms('host');
    await setUp(tester, OnlineAuctionScreen(players: allPlayers, backend: rooms));
    await tester.enterText(find.byKey(const Key('name')), 'Asha');
    await tester.tap(find.byKey(const Key('team-rcb')));
    await tester.tap(find.byKey(const Key('create')));
    await tester.pump();
    await tester.pump();
    final code = (tester.widget(find.byKey(const Key('room-code'))) as Text).data!;
    expect(find.textContaining('Asha (host) — you'), findsOneWidget);

    // A friend on another device joins as Mumbai.
    await rooms.asPlayer('friend').update(code, (r) => r.join('friend', 'Ben', 'mi'));
    await tester.pump();
    expect(find.text('Ben'), findsOneWidget);
    expect(find.textContaining('2 of 10 seats taken'), findsOneWidget);

    await tester.tap(find.byKey(const Key('start')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(rooms.peek(code)!.status, RoomStatus.live);
    expect(find.byKey(const Key('player-name')), findsOneWidget);
    expect(find.textContaining('Room $code'), findsOneWidget);
    await tearDown(tester);
  });

  testWidgets('joining with a wrong code shows a clear error', (tester) async {
    await setUp(tester, OnlineAuctionScreen(players: allPlayers, backend: MemoryRooms('me')));
    await tester.enterText(find.byKey(const Key('code')), 'ZZZZZ');
    await tester.tap(find.byKey(const Key('join')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Room ZZZZZ not found.'), findsOneWidget);
    await tearDown(tester);
  });
}
