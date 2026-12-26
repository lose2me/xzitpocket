import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/agenda_calendar.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/messages.dart';
import 'package:xzitpocket/platform/device.dart';
import 'package:xzitpocket/ui/agenda_repeat_controls.dart';
import 'package:xzitpocket/ui/kit.dart';
import 'support.dart';

class _Device extends Device {
  bool allowed = true, readOnly = false;
  int prompts = 0;
  final calls = <Json>[];
  String? latest;
  Completer<void>? block;
  final started = Completer<void>();
  @override
  Future<bool> calendarPermission() async {
    prompts++;
    return allowed;
  }

  @override
  Future<void> save(String contents) async {
    if (readOnly) throw PlatformException(code: 'full');
    latest = contents;
  }

  @override
  Future<void> syncAgenda(String raw) async {
    if (!allowed) throw PlatformException(code: 'denied');
    calls.add(jsonDecode(raw) as Json);
    if (!started.isCompleted) started.complete();
    await block?.future;
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Strings.load();
  });
  final start = monday.date;
  Agenda event({String name = '阅读', Json rule = const {}, String? seat}) =>
      Agenda(
        id: 'one',
        title: name,
        date: start,
        span: const Span(1380, 1490),
        seat: seat,
        room: 'A101',
        note: 'x',
        reminder: 10,
        repeat: rule,
      );
  List<Json> entries(List<Agenda> items, {bool harmony = false}) {
    final value = Archive.read(
      AgendaCalendar.encode((
        items: items,
        today: start,
        harmony: harmony,
        messages: const Messages(),
      )),
    );
    expect(value['kind'], 'agenda');
    expect(value['alarm'], null);
    return objects(value['events']);
  }

  test(
    'first selected occurrence anchors COUNT, matching both imported limits and overnight duration',
    () {
      final series = event(
        rule: {
          'unit': 2,
          'interval': 2,
          'days': [3, 4],
          'count': 8,
          'until': start.addDays(16).iso,
        },
      );
      final e = entries([series]).single;
      expect(e['begin'], start.addDays(2).at(1380).millisecondsSinceEpoch);
      expect(e['end'], start.addDays(3).at(50).millisecondsSinceEpoch);
      final rule = object(e['rule']);
      expect(rule['count'], 3);
      expect(
        rule['rrule'],
        'FREQ=WEEKLY;INTERVAL=2;BYDAY=WE,TH;WKST=MO;COUNT=3',
      );
      expect(rule.containsKey('expire'), isFalse);
      expect(e['description'], 'x');
      final exam = entries([
        event(rule: {'unit': 1}, seat: '18'),
      ]).single;
      expect(exam['rule'], isNull);
      expect(exam['description'], '座位 18\nx');
    },
  );

  test(
    'monthly and annual rules use inclusive local midnight and skip impossible dates',
    () {
      final data = entries([
        event(
          rule: {
            'unit': 4,
            'days': [4],
            'ordinal': -1,
            'until': '2027-01-31',
          },
        ),
      ]).single;
      final rule = object(data['rule']);
      expect(rule.str('rrule'), contains('BYDAY=-1TH;UNTIL='));
      expect(
        rule['expire'],
        DateTime(2027, 1, 31, 23, 59, 59).millisecondsSinceEpoch,
      );
      expect(rule.str('rrule'), endsWith('Z'));
      final year = entries([
        event(
          rule: {
            'unit': 5,
            'months': [11, 2, 4],
          },
        ),
      ]).single;
      expect(
        object(year['rule'])['rrule'],
        'FREQ=YEARLY;INTERVAL=1;BYMONTHDAY=21;BYMONTH=2,4,11',
      );
      expect(year['begin'], DateTime(2027, 2, 21, 23).millisecondsSinceEpoch);
      expect(
        () => entries([
          event(
            rule: {
              'unit': 2,
              'days': [3],
              'until': start.iso,
            },
          ),
        ]),
        throwsFormatException,
      );
      final special = entries([
        event(
          rule: {
            'unit': 4,
            'days': [4],
            'ordinal': -1,
            'until': '2027-04-30',
          },
        ),
      ], harmony: true);
      expect(
        special.map(
          (e) => DateTime.fromMillisecondsSinceEpoch(e.integer('begin')).iso,
        ),
        ['2026-12-31', '2027-01-28', '2027-02-25', '2027-03-25', '2027-04-29'],
      );
      expect(special.every((e) => e['rule'] == null), isTrue);
    },
  );

  test(
    'ordered expansion equals day queries across short months and leap years',
    () {
      final end = DateTime(2030, 1, 1);
      for (final rule in <Json>[
        {'unit': 1, 'interval': 7, 'count': 66},
        {
          'unit': 2,
          'interval': 3,
          'days': [7, 1, 3],
        },
        {
          'unit': 3,
          'monthDays': [1, 15, 31, -1],
        },
        {
          'unit': 4,
          'ordinal': -1,
          'days': [1, 2, 3],
        },
        {
          'unit': 4,
          'ordinal': 5,
          'days': [1, 2, 3],
          'count': 20,
        },
        {
          'unit': 5,
          'months': [2, 6, 11, 12],
          'monthDays': [29],
          'count': 7,
        },
      ]) {
        final p = AgendaPattern(start, rule);
        expect(p.through(end).toList(), [
          for (var d = start; !d.isAfter(end); d = d.addDays(1))
            if (p.matches(d)) d,
        ]);
      }
    },
  );

  test(
    'calendar opt-in is device local and cannot be turned on by a backup',
    () async {
      final d = _Device()..allowed = false;
      final m = AppModel(device: d);
      addTearDown(m.dispose);
      m.restore(Archive(Library(agenda: [event()])));
      await m.saved;
      await m.agendaSync.reconcile();
      expect(d.calls, isEmpty);
      expect(d.prompts, 0);
      await expectLater(m.agendaSync.configure(true), throwsFormatException);
      expect(m.agendaSync.enabled, isFalse);
      expect(m.library.agenda, hasLength(1));
      d.allowed = true;
      await m.agendaSync.configure(true);
      final snapshot = Archive.read(d.latest!);
      expect(d.calls, hasLength(1));
      expect(object(snapshot['prefs'])['agendaCalendarVersion'], isNotNull);
      expect(Archive(m.library).encode(), isNot(contains('agendaCalendar')));
      await m.agendaSync.reconcile();
      expect(d.calls, hasLength(1));
      d.allowed = false;
      await m.agendaSync.configure(false, cleanup: false);
      expect(m.agendaSync.enabled, isFalse);
      expect(d.prompts, 2);
      expect(d.calls, hasLength(1));
    },
  );

  test(
    'changes made during an in-flight write win, and deleting the last event clears only the agenda scope',
    () async {
      final d = _Device()..block = Completer();
      final m = AppModel(device: d);
      addTearDown(m.dispose);
      m.setAgenda(event());
      final pending = m.agendaSync.configure(true);
      await d.started.future;
      m.setAgenda(event(name: '夜读'));
      final next = m.agendaSync.reconcile();
      d.block!.complete();
      await Future.wait([pending, next]);
      expect(objects(d.calls.last['events']).single['title'], '夜读');
      expect(m.agendaSync.pending, isFalse);
      m.restore(Archive(Library()));
      await m.agendaSync.reconcile();
      expect(d.calls.last, {'kind': 'agenda', 'events': [], 'alarm': null});
    },
  );

  test(
    'save failure or revoked permission leaves the agenda retryable without a background prompt',
    () async {
      final d = _Device();
      final m = AppModel(device: d);
      addTearDown(m.dispose);
      await m.agendaSync.configure(true);
      d.readOnly = true;
      m.setAgenda(event());
      await m.agendaSync.reconcile();
      expect(m.saveError, isNotNull);
      expect(d.calls, hasLength(1));
      d.readOnly = false;
      d.allowed = false;
      m.changed();
      await m.agendaSync.reconcile();
      expect(m.agendaSync.error, isNotNull);
      expect(m.agendaSync.pending, isTrue);
      expect(d.prompts, 1);
      d.allowed = true;
      await m.agendaSync.reconcile();
      expect(m.agendaSync.error, isNull);
      expect(m.agendaSync.pending, isFalse);
      expect(d.calls, hasLength(2));
    },
  );

  testWidgets(
    'monthly, yearly and ordinal selection keep independent values and a single end condition',
    (t) async {
      setup(t, const Size(360, 780));
      final m = fixture();
      addTearDown(m.dispose);
      Json values = {'unit': 3};
      await show(
        t,
        m,
        Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (c, set) => AgendaRepeatControls(
                date: start,
                value: values,
                onChanged: (next) => set(() => values = next),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String name) async {
        final f = find.text(name).last;
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      Future<void> custom() async {
        await tap('重复');
        await tap('自定义');
      }

      Future<void> setWheel(String name, int value) async {
        final picker = t.widget<NexioNumberPicker>(
          find.byWidgetPredicate(
            (w) => w is NexioNumberPicker && w.label == name,
          ),
        );
        picker.controller.jumpToValue(value);
        await t.pumpAndSettle();
      }

      await custom();
      await tap('按月');
      await tap('多选日期');
      await tap('31');
      await tap('每月最后一天');
      expect(values, {'unit': 3});
      await tap('确定');
      expect(values['monthDays'], [-1, 21, 31]);
      expect(find.text('每月 21 31 日 每月最后一天'), findsOneWidget);
      await custom();
      await tap('按月');
      await tap('星期');
      await setWheel('每月第几个', 5);
      await setWheel('星期', 10);
      await tap('三');
      await tap('确定');
      expect(values['monthDays'], isNull);
      expect(values['days'], [1, 3]);
      expect(values['ordinal'], -1);
      expect(find.text('每月最后一个周一 周三'), findsOneWidget);
      await custom();
      await tap('重复频率');
      await tap('年');
      await tap('2月');
      await tap('确定');
      expect(values['months'], [2, 12]);
      expect(values.containsKey('ordinal'), isFalse);
      expect(find.text('每年 2月 12月 21 日'), findsOneWidget);
      await tap('结束重复');
      await tap('永不');
      await tap('次数');
      await tap('确定');
      expect(values['count'], 10);
      await tap('重复');
      await tap('每周');
      expect(values, {'unit': 2, 'interval': 1, 'count': 10});
      await tap('结束重复');
      await tap('次数');
      await tap('时间');
      await tap('确定');
      expect(values.containsKey('count'), isFalse);
      expect(values['until'], '2027-12-21');
      expect(find.text('2027年12月21日 周二'), findsOneWidget);
      await tap('结束重复');
      await tap('时间');
      await tap('永不');
      await tap('确定');
      expect(values.containsKey('until'), isFalse);
      await custom();
      await setWheel('重复间隔', 2);
      await tap('三');
      await tap('取消');
      expect(values, {'unit': 2, 'interval': 1});
      await tap('重复');
      await tap('不重复');
      expect(values, isEmpty);
      expect(find.text('结束重复'), findsNothing);
      await close(t);
    },
  );
}
