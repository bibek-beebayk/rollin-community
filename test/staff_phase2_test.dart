import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_chat/models/room.dart';
import 'package:staff_chat/models/support.dart';
import 'package:staff_chat/utils/desk_sort.dart';
import 'package:staff_chat/widgets/desk_chat_list.dart';
import 'package:staff_chat/widgets/desk_stations.dart';
import 'package:staff_chat/widgets/member_sheet.dart';

const me = 1;

String ago(int minutes) =>
    DateTime.now().subtract(Duration(minutes: minutes)).toIso8601String();

Room chat(int id, String name,
        {int? handler, int? waiting, int active = 0, int unread = 0, int? queue}) =>
    Room.fromJson({
      'id': id,
      'name': 'chat_$name',
      'client': {'id': 100 + id, 'username': name, 'user_type': 'player'},
      'current_handler': handler == null ? null : {'id': handler},
      'awaiting_reply': waiting != null,
      'waiting_since': waiting == null ? null : ago(waiting),
      'last_activity': ago(waiting ?? active),
      'unread_count': unread,
      'queue': queue,
      'queue_name': queue == null ? null : 'Station $queue',
    });

Room station(int id, {int? holder, int waiting = 0, bool inactive = false}) =>
    Room.fromJson({
      'id': id,
      'name': 'Station $id',
      'staff': holder == null ? null : {'id': holder, 'username': 'staff$holder'},
      'waiting_chats': waiting,
      'is_inactive': inactive,
    });

Widget host(Widget child) => MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  final chats = [
    chat(1, 'answered', handler: me, active: 1),
    chat(2, 'shortwait', waiting: 2, queue: 2),
    chat(3, 'longwait', handler: 9, waiting: 30, queue: 1, unread: 3),
  ];
  List<int> ids(List<Room> rooms) => [for (final r in rooms) r.id];

  test('chats sort the way the website sorts them', () {
    expect(ids(deskChats(chats, myId: me)), [3, 2, 1]);
    expect(ids(deskChats(chats, myId: me, sort: DeskSort.newestActivity)),
        [1, 2, 3]);
    expect(ids(deskChats(chats, myId: me, sort: DeskSort.unreadFirst)),
        [3, 2, 1]);
    expect(ids(deskChats(chats, myId: me, sort: DeskSort.mineFirst)),
        [1, 2, 3]);
    expect(ids(deskChats(chats, myId: me, sort: DeskSort.unclaimedFirst)),
        [2, 3, 1]);
    expect(
        ids(deskChats(chats,
            myId: me, sort: DeskSort.byStation, stationOrder: [1, 2])),
        [3, 2, 1]);
  });

  test('filters, search and station narrow the list', () {
    expect(ids(deskChats(chats, myId: me, filter: DeskFilter.mine)), [2, 1]);
    expect(ids(deskChats(chats, myId: me, filter: DeskFilter.unanswered)),
        [3, 2]);
    expect(ids(deskChats(chats, myId: me, search: 'SHORT')), [2]);
    expect(ids(deskChats(chats, myId: me, stationId: 1)), [3]);
  });

  test('ages are short', () {
    final now = DateTime(2026, 1, 10, 12);
    expect(shortAge(now, now), 'now');
    expect(shortAge(now.subtract(const Duration(minutes: 7)), now), '7m');
    expect(shortAge(now.subtract(const Duration(hours: 3)), now), '3h');
    expect(shortAge(now.subtract(const Duration(days: 2)), now), '2d');
  });

  testWidgets('chat list filters when a chip is tapped', (tester) async {
    Room? opened;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(
        body: DeskChatList(
          chats: chats,
          stations: [station(1, holder: me), station(2, holder: me)],
          myId: me,
          onOpen: (room) => opened = room,
        ),
      ),
    ));
    // Opens on the chats waiting for a reply.
    expect(find.text('answered'), findsNothing);
    await tester.tap(find.text('All 3'));
    await tester.pump();
    expect(find.text('answered'), findsOneWidget);
    await tester.tap(find.text('Waiting 2'));
    await tester.pump();
    expect(find.text('answered'), findsNothing);

    await tester.tap(find.text('longwait'));
    expect(opened?.id, 3);

    // Pick one station, then go back to all of them.
    await tester.tap(find.text('All stations'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Station 2').last);
    await tester.pumpAndSettle();
    expect(find.text('longwait'), findsNothing);
    await tester.tap(find.text('Station 2').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All stations').last);
    await tester.pumpAndSettle();
    expect(find.text('longwait'), findsOneWidget);
  });

  testWidgets('off duty view offers join, take over and start shift',
      (tester) async {
    final calls = <String>[];
    final actions = StationActions(
      join: (s) => calls.add('join ${s.id}'),
      leave: (s) => calls.add('leave ${s.id}'),
      takeOver: (s) => calls.add('take ${s.id}'),
      joinAll: () => calls.add('all'),
      endShift: () => calls.add('end'),
    );
    await tester.pumpWidget(host(OffDutyView(
      stations: [
        station(1, waiting: 2),
        station(2, holder: 5, inactive: true),
        station(3, holder: 6),
      ],
      summary: const SupportSummary(waitingTotal: 2),
      myId: me,
      busy: false,
      actions: actions,
    )));

    await tester.tap(find.text('Start shift (1 free station)'));
    await tester.tap(find.text('Join'));
    await tester.tap(find.text('Take over'));
    expect(calls, ['all', 'join 1', 'take 2']);
    expect(find.textContaining('staff6'), findsOneWidget);
  });

  testWidgets('station bar expands to leave or end the shift', (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(host(StationBar(
      stations: [station(1, holder: me, waiting: 1), station(2, waiting: 4)],
      summary: const SupportSummary(unroutedCount: 1),
      myId: me,
      busy: false,
      actions: StationActions(
        join: (s) => calls.add('join ${s.id}'),
        leave: (s) => calls.add('leave ${s.id}'),
        takeOver: (_) {},
        joinAll: () {},
        endShift: () => calls.add('end'),
      ),
    )));
    expect(find.text('On duty · 1 station · 1 waiting'), findsOneWidget);
    expect(find.textContaining('Station 2 has 4 waiting'), findsOneWidget);
    expect(find.text('End shift'), findsNothing);

    await tester.tap(find.text('On duty · 1 station · 1 waiting'));
    await tester.pump();
    await tester.tap(find.text('Leave'));
    await tester.tap(find.text('End shift'));
    expect(calls, ['leave 1', 'end']);
  });

  testWidgets('player info shows account facts and requests', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(
        body: MemberDetails(
          load: () async => MemberDetail.fromJson({
            'id': 5,
            'username': 'sam',
            'email': 'sam@example.test',
            'user_type': 'player',
            'streak': {'current_streak': 4, 'target_days': 30},
            'rewards': {
              'lifetime_paid': '12.50',
              'counts': {'pending': 1},
            },
            'recent_requests': [
              {
                'source_label': 'Points',
                'status': 'pending',
                'status_label': 'Pending',
                'amount': '500',
                'unit': 'pts',
              }
            ],
          }),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('4 / 30 days'), findsOneWidget);
    expect(find.text(r'$12.50'), findsOneWidget);
    expect(find.text('500 pts · Points'), findsOneWidget);
  });
}
