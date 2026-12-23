import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:xzitpocket/data/archive.dart';
import 'package:xzitpocket/data/mcp/local.dart';
import 'package:xzitpocket/data/mcp/session.dart';
import 'package:xzitpocket/data/model.dart';
import 'package:xzitpocket/domain/agenda.dart';
import 'package:xzitpocket/domain/course.dart';
import 'package:xzitpocket/domain/plans.dart';
import 'package:xzitpocket/domain/schedule.dart';
import 'package:xzitpocket/domain/values.dart';

void main() {
  final monday = DateTime(2026, 12, 21);
  late DateTime now;
  late AppModel m;
  late McpSession writer;
  late bool accepted;
  setUp(() {
    now = monday.at(390);
    accepted = true;
    m = AppModel(
      clock: () => now,
      persistent: false,
      data: Library(
        schedules: [
          Schedule(
            start: monday,
            courses: [
              Course(
                name: '函数分析',
                day: 1,
                weeks: [1, 2, 3],
                teacher: '老师',
                note: '私密',
                weekNotes: {1: '口试', 2: '复习'},
                room: '主楼',
              ),
            ],
          ),
        ],
        agenda: [
          Agenda(title: '私人日程', date: monday, span: const Span(550, 595)),
        ],
      ),
    );
    writer = McpSession(m, approve: (_) async => accepted);
  });
  tearDown(() {
    writer.close();
    m.dispose();
  });
  Json confirm(Json p) => {'pending_id': p['pending_id'], 'confirm': true};
  Future<void> apply(String name, Json args) async {
    final before = jsonEncode(m.library.toJson());
    final p = await writer.invoke(name, args);
    expect(p['applied'], false);
    expect(jsonEncode(m.library.toJson()), before);
    expect((await writer.invoke(name, confirm(p)))['applied'], true);
    await expectLater(writer.invoke(name, confirm(p)), throwsFormatException);
  }

  test(
    'loopback HTTP enforces authorization, origin, request limits and lifecycle',
    () async {
      final client = HttpClient()..findProxy = (_) => 'DIRECT';
      final local = await LocalMcp.start(McpSession(m), port: 0);
      addTearDown(() async {
        await local.stop();
        client.close(force: true);
      });
      Future<(int, Json)> send(
        String method, {
        String? token,
        bool notify = false,
        bool origin = false,
        bool huge = false,
        String? tool,
      }) async {
        final request = await client.postUrl(local.endpoint);
        request.headers.contentType = ContentType.json;
        request.headers.set(
          HttpHeaders.acceptHeader,
          'application/json, text/event-stream',
        );
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer ${token ?? local.token}',
        );
        if (origin) request.headers.set('Origin', 'https://example.org');
        request.write(
          jsonEncode({
            'jsonrpc': '2.0',
            if (!notify) 'id': 1,
            'method': method,
            'params': {
              'protocolVersion': '2025-11-25',
              'name': ?tool,
              if (huge) 'pad': '0' * 66000,
            },
          }),
        );
        final response = await request.close();
        final text = await utf8.decoder.bind(response).join();
        return (
          response.statusCode,
          text.isEmpty ? <String, dynamic>{} : object(jsonDecode(text)),
        );
      }

      expect((await send('initialize', token: 'wrong')).$1, 401);
      expect((await send('initialize', origin: true)).$1, 403);
      expect((await send('initialize', huge: true)).$1, 413);
      expect(
        (await send('initialize')).$2['result']['protocolVersion'],
        '2025-11-25',
      );
      expect((await send('notifications/initialized', notify: true)).$1, 202);
      final list = (await send('tools/list')).$2;
      expect(objects(list['result']['tools']).length, 7);
      expect(jsonEncode(list), isNot(contains('delete_course')));
      final read = (await send('tools/call', tool: 'get_courses_on_date')).$2;
      final text = jsonEncode(read);
      expect(text, contains('函数分析'));
      for (final value in ['口试', '私密', '老师', '私人日程', local.token]) {
        expect(text, isNot(contains(value)));
      }
      expect(
        (await send(
          'tools/call',
          tool: 'delete_course',
        )).$2['result']['isError'],
        true,
      );
      expect((await send('unknown')).$2['error']['code'], -32601);
      await local.stop();
      await expectLater(
        local.session.invoke('get_semester_info', {}),
        throwsFormatException,
      );
    },
  );
  test(
    'weekly and next searches use actual holiday decisions and optional private fields',
    () async {
      final details = McpSession(m, privateDetails: true);
      expect(
        (await details.invoke('get_next_class', {}))['course']['note'],
        '口试',
      );
      expect(
        (await writer.invoke('search_courses', {'query': '口试'}))['courses'],
        isEmpty,
      );
      expect(
        (await details.invoke('search_courses', {'query': '口试'}))['courses'],
        hasLength(1),
      );
      await apply('add_holiday', {'start_date': monday.iso, 'name': '假日'});
      expect(
        (await writer.invoke('get_week_courses', {}))['days'][0]['courses'],
        isEmpty,
      );
      expect(
        (await writer.invoke('get_next_class', {}))['date'],
        monday.addDays(7).iso,
      );
      await apply('remove_holiday', {'date': monday.iso});
      expect(m.schedule.holidays, isEmpty);
      details.close();
    },
  );
  test(
    'special block query uses actual seasonal routine rather than mirror (#126)',
    () async {
      Json plan(String title, int id, int month) => {
        'id': id,
        'name': title,
        'effectiveMonth': month,
        'effectiveDay': 1,
        'specialBlocks': [
          {
            'id': id,
            'name': title,
            'startTime': '06:00',
            'endTime': '06:40',
            'items': [
              {'id': id, 'name': '$title早读', 'startDay': 1, 'endDay': 2},
            ],
          },
        ],
      };
      m.schedule.routine = m.schedule.routine.withPlans([
        plan('夏', 1, 5),
        plan('冬', 2, 10),
      ]);
      for (final (date, id, label) in [
        ('2027-01-01', 2, '冬'),
        ('2027-06-01', 1, '夏'),
      ]) {
        final data = await writer.invoke('get_special_blocks', {'date': date});
        expect(data['routine'], id);
        expect(data['specialBlocks'][0]['items'][0]['name'], '$label早读');
      }
      await apply('add_special_course', {
        'name': '晨练',
        'days': [1, 2, 5],
        'start_time': '06:45',
        'end_time': '07:00',
      });
      expect(
        (await writer.invoke('get_special_courses', {'day': 5}))['count'],
        1,
      );
      await apply('update_special_course', {
        'block_name': '晨练',
        'day_of_week': 5,
        'item_name': '跑步',
      });
      expect(m.schedule.on(monday.addDays(4)).single.title, '跑步');
      await apply('delete_special_course', {
        'block_name': '晨练',
        'day_of_week': 5,
      });
      expect(m.schedule.on(monday.addDays(4)), isEmpty);
      expect(
        (await writer.invoke('get_special_blocks', {
          'date': '2027-06-01',
        }))['specialBlocks'],
        hasLength(1),
      );
    },
  );
  test(
    'preview expires, rejects stale and declined edits, and never crosses schedules',
    () async {
      final args = {'course_name': '函数分析'};
      final stale = await writer.invoke('delete_course', args);
      now = now.add(const Duration(minutes: 5));
      await expectLater(
        writer.invoke('delete_course', confirm(stale)),
        throwsFormatException,
      );
      final changed = await writer.invoke('delete_course', args);
      m.schedule.weeks = 19;
      await expectLater(
        writer.invoke('delete_course', confirm(changed)),
        throwsFormatException,
      );
      accepted = false;
      final reject = await writer.invoke('delete_course', args);
      await expectLater(
        writer.invoke('delete_course', confirm(reject)),
        throwsFormatException,
      );
      expect(m.schedule.courses, hasLength(1));
      accepted = true;
      final pending = await writer.invoke('delete_course', args);
      m.library.add(Schedule(name: '另一个'));
      await expectLater(
        writer.invoke('delete_course', confirm(pending)),
        throwsFormatException,
      );
      expect(m.library.schedules.first.courses, hasLength(1));
    },
  );
  test(
    'in-flight confirmations cannot overwrite a newer manual edit',
    () async {
      final gate = Completer<bool>();
      final session = McpSession(m, approve: (_) => gate.future);
      final p = await session.invoke('set_semester_info', {'total_weeks': 21});
      final future = session.invoke('set_semester_info', confirm(p));
      await expectLater(
        session.invoke('set_semester_info', confirm(p)),
        throwsFormatException,
      );
      m.schedule.weeks = 22;
      gate.complete(true);
      await expectLater(future, throwsFormatException);
      expect(m.schedule.weeks, 22);
      session.close();
    },
  );
  test(
    'one-week move transfers only its note, cancellation and undo are atomic',
    () async {
      await apply('move_course_occurrence', {
        'from_date': monday.iso,
        'to_date': monday.addDays(9).iso,
        'start_section': 3,
      });
      expect(m.schedule.courses, hasLength(2));
      expect(m.schedule.courses.first.weeks, {2, 3});
      expect(m.schedule.courses.first.weekNotes, {2: '复习'});
      expect(m.schedule.courses.last.weekNotes, {2: '口试'});
      expect(m.schedule.courses.last.first, 3);
      await apply('cancel_class_on_date', {'date': monday.addDays(9).iso});
      expect(m.schedule.courses, hasLength(1));
      await apply('undo_last_change', {});
      expect(m.schedule.courses, hasLength(2));
      await expectLater(
        writer.invoke('undo_last_change', {}),
        throwsFormatException,
      );
    },
  );
  test(
    'validated custom course, sections, semester edits and ambiguous removals',
    () async {
      await apply('add_course', {
        'name': '函数分析',
        'day_of_week': 3,
        'weeks': [3, 4],
        'start_time': '23:00',
        'end_time': '00:30',
      });
      final id = m.schedule.courses.last.id;
      expect(m.schedule.courses.last.custom?.duration, 90);
      await expectLater(
        writer.invoke('delete_course', {'course_name': '函数分析'}),
        throwsFormatException,
      );
      await apply('update_course', {
        'course_id': id,
        'name': '实变',
        'start_section': 4,
        'week_type': 2,
      });
      expect(m.schedule.courses.last.custom, isNull);
      expect(m.schedule.courses.last.weeks.every((e) => e.isEven), true);
      await apply('delete_course', {'course_id': id});
      await apply('set_semester_info', {'total_weeks': 17});
      expect(m.schedule.weeks, 17);
      for (final args in [
        {
          'weeks': [101],
        },
        {'day_of_week': 8},
        {'unknown': 42},
        {'teacher': '隐私'},
        {
          'weeks': [true],
        },
      ]) {
        await expectLater(
          writer.invoke('update_course', {'course_name': '函数分析', ...args}),
          throwsFormatException,
        );
      }
    },
  );
}
