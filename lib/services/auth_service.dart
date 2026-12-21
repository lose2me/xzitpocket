import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:html/dom.dart' as html_dom;
import 'package:html/parser.dart' as html_parser;

import '../constants/network_config.dart';
import '../constants/time_slots.dart';
import '../models/academic.dart';
import '../models/course.dart';
import '../utils/course_text_parser.dart';
import '../utils/json_object.dart';
import '../utils/week_calculator.dart';
import 'cas_service.dart';
import 'talker.dart';

class _JwSessionExpired extends AuthException {
  _JwSessionExpired(this.reason) : super('教务会话已失效，请重新登录');
  final String reason;
}

class AuthService {
  AuthService({CasService? casService})
    : _casService = casService ?? CasService();

  final CasService _casService;

  // A rejected session needs a fresh ticket and cookie jar. Never retry a
  // credential error, an unexpected response, or a failed optional fetch.
  Future<T> _withJwSession<T>(
    String studentId,
    String password,
    Future<T> Function(Dio dio) read,
  ) async {
    for (var attempt = 0; ; attempt++) {
      talker.debug('[AUTH] 建立教务会话 第${attempt + 1}/2 次');
      final session = await _casService.loginJw(studentId, password);
      try {
        return await read(session.dio);
      } on _JwSessionExpired catch (error, stackTrace) {
        final action = attempt == 0 ? '重建会话并重试' : '已到重试上限';
        talker.warning('[AUTH] ${error.reason}，$action', error, stackTrace);
        if (attempt > 0) rethrow;
      } finally {
        session.close();
        talker.debug('[AUTH] 教务会话已关闭');
      }
    }
  }

  Future<LoginResult> loginAndFetch(String studentId, String password) =>
      _withJwSession(studentId, password, _fetchSchedule);

  Future<ExamResult> fetchExams(String studentId, String password) =>
      _withJwSession(studentId, password, _fetchExams);

  Future<(LoginResult, ExamResult?, GradeResult?, AcademicStatus?)>
  loginAndFetchAll(
    String studentId,
    String password, {
    bool fetchExams = true,
    bool fetchGrades = true,
    bool fetchAcademic = true,
    Future<void> Function(LoginResult schedule)? onScheduleReady,
  }) => _withJwSession(studentId, password, (dio) async {
    // Commit login once the schedule is valid. Other requests are optional.
    final schedule = await _fetchSchedule(dio);
    if (onScheduleReady != null) await onScheduleReady(schedule);

    final exams = fetchExams ? await _tryFetch(() => _fetchExams(dio)) : null;
    final grades = fetchGrades
        ? await _tryFetch(() => _fetchGrades(dio))
        : null;
    final academic = fetchAcademic
        ? await _tryFetch(() => _fetchAcademicStatus(dio))
        : null;
    return (schedule, exams, grades, academic);
  });

  /// Runs an optional OA fetch, returning null on failure so the login result
  /// stays valid when a single enrichment request fails.
  Future<T?> _tryFetch<T>(Future<T> Function() fetch) async {
    try {
      return await fetch();
    } catch (error, stackTrace) {
      talker.warning('教务附加数据加载失败', error, stackTrace);
      return null;
    }
  }

  Future<(GradeResult, AcademicStatus)> fetchGradesAndAcademic(
    String studentId,
    String password,
  ) => _withJwSession(studentId, password, (dio) async {
    final results = await Future.wait([
      _fetchGrades(dio),
      _fetchAcademicStatus(dio),
    ]);
    return (results[0] as GradeResult, results[1] as AcademicStatus);
  });

  static void _checkJwResponse(Response response, String label) {
    final status = response.statusCode ?? 0;
    if (status == 401) throw _JwSessionExpired('$label HTTP 401');
    if (status >= 300 && status < 400) {
      final location = response.headers.value('location');
      final target = location == null ? null : Uri.tryParse(location);
      if (target != null) {
        final uri = response.realUri.resolveUri(target);
        if ((uri.host == jwHost && uri.path.endsWith('/login_slogin.html')) ||
            (uri.host == Uri.parse(casBaseUrl).host &&
                const {'/cas', '/cas/', '/cas/login'}.contains(uri.path))) {
          throw _JwSessionExpired('$label HTTP $status 跳转到登录页');
        }
      }
      throw AuthException('查询$label时教务系统返回了意外跳转，请检查网络后重试');
    }
    final body = response.data;
    if (status != 200 ||
        body == null ||
        (body is String && body.trim().isEmpty)) {
      throw AuthException('未获取到$label数据，请稍后重试');
    }
    if (body is String &&
        body.trimLeft().startsWith('<') &&
        (body.contains('用户登录') ||
            body.contains('统一身份认证') ||
            body.contains('login_slogin.html'))) {
      throw _JwSessionExpired('$label 返回登录页面');
    }
  }

  Future<Map<String, dynamic>> _postJw(
    Dio dio,
    String label,
    String url, {
    required Map<String, String> data,
  }) async {
    talker.debug('[AUTH] 查询$label 学年=${data['xnm']} 学期=${data['xqm']}');
    final response = await dio.post(
      url,
      data: data,
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        // Keep 302s visible even when their response body is empty.
        followRedirects: false,
        responseType: ResponseType.plain,
        validateStatus: (s) => s != null && (s < 400 || s == 401),
      ),
    );
    _checkJwResponse(response, label);
    final object = tryDecodeJsonObject(response.data);
    if (object == null) {
      talker.warning('[AUTH] $label 响应无法解析为 JSON 对象');
      throw AuthException('教务系统返回的$label格式异常，请稍后重试');
    }
    return object;
  }

  static List<Map<String, dynamic>> _rows(Object? rows, String label) {
    talker.debug(
      '[AUTH] $label JSON 解析完成 rows=${rows.runtimeType} '
      'count=${rows is List ? rows.length : '-'}',
    );
    if (rows is! List || rows.any((row) => row is! Map<String, dynamic>)) {
      throw AuthException('教务系统返回的$label列表格式异常');
    }
    return rows.cast<Map<String, dynamic>>();
  }

  Future<LoginResult> _fetchSchedule(Dio dio) async {
    final (year, term) = getCurrentSchoolTerm();
    final xqm = term * term * 3;

    final data = await _postJw(
      dio,
      '课表',
      '$jwBaseUrl/kbcx/xskbcx_cxXsKb.html?gnmkdm=N2151',
      data: {'xnm': year.toString(), 'xqm': xqm.toString()},
    );
    final kbList = _rows(data['kbList'], '课表');
    talker.debug('[AUTH] 课表学生信息 xsxx=${data['xsxx'].runtimeType}');
    final xsxx = data['xsxx'] ?? <String, dynamic>{};
    if (xsxx is! Map<String, dynamic>) {
      throw AuthException('课表中的学生信息格式异常');
    }

    final courses = <Course>[];
    int colorIdx = 0;
    final colorMap = <String, int>{};

    for (final c in kbList) {
      final name = c['kcmc'];
      final title = name is String ? name.trim() : '';
      if (title.isEmpty) {
        throw AuthException('解析课表失败：存在课程名称为空的数据');
      }

      final courseId = c['kch']?.toString() ?? '';
      final colorKey = courseId.isNotEmpty ? courseId : title;
      if (!colorMap.containsKey(colorKey)) {
        colorMap[colorKey] = colorIdx % Course.colors.length;
        colorIdx++;
      }

      final weekday = _parseInt(c['xqj']);
      if (weekday == null || weekday < 1 || weekday > 7) {
        throw AuthException('解析课程"$title"失败：星期信息无效');
      }

      final sessions = parseSessionRanges(
        c['jc']?.toString() ?? '',
        minSession: 1,
        maxSession: kTimeSlots.length,
      );
      if (sessions == null) {
        throw AuthException('解析课程"$title"失败：节次信息无效');
      }

      final weeks = parseWeekRanges(c['zcd']?.toString() ?? '');
      if (weeks == null) {
        throw AuthException('解析课程"$title"失败：周次信息无效');
      }

      courses.add(
        Course(
          title: title,
          teacher: c['xm']?.toString() ?? '',
          weekday: weekday,
          sessions: sessions,
          weeks: weeks,
          campus: c['xqmc']?.toString() ?? '',
          place: c['cdmc']?.toString() ?? '',
          colorIndex: colorMap[colorKey]!,
          courseId: courseId,
        ),
      );
    }

    talker.info('[AUTH] 课表校验成功 共 ${courses.length} 门课');
    final (collegeName, majorName) = await _fetchStudentProfile(dio);

    return LoginResult(
      studentId: xsxx['XH']?.toString().trim(),
      studentName: xsxx['XM']?.toString().trim(),
      collegeName: collegeName,
      className: xsxx['BJMC']?.toString().trim(),
      majorName: majorName,
      courses: courses,
    );
  }

  /// Fetches the college and major names from the personal-info page. The
  /// profile page is supplementary; failures return empty values and never
  /// fail a successful schedule login.
  Future<(String, String)> _fetchStudentProfile(Dio dio) async {
    try {
      final response = await dio.get(
        '$jwBaseUrl/xsxxxggl/xsgrxxwh_cxXsgrxx.html?gnmkdm=N100801&layout=default',
        options: Options(responseType: ResponseType.plain),
      );
      final body = response.data?.toString() ?? '';
      if (body.contains('用户登录')) return ('', '');

      final document = html_parser.parse(body);
      var collegeName = '';
      var majorName = '';
      for (final label in document.querySelectorAll('label')) {
        final labelText = label.text.replaceAll(RegExp(r'\s+'), '');
        final isCollege = labelText.contains('学院名称');
        final isMajor = labelText.contains('专业名称');
        if (!isCollege && !isMajor) continue;
        final value = label.parent?.querySelector('.form-control-static')?.text;
        final normalized = value?.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';
        if (normalized.isEmpty) continue;
        if (isCollege && collegeName.isEmpty) collegeName = normalized;
        if (isMajor && majorName.isEmpty) majorName = normalized;
      }
      return (collegeName, majorName);
    } catch (error, stackTrace) {
      talker.warning('[AUTH] 学籍附加信息加载失败', error.runtimeType, stackTrace);
    }
    return ('', '');
  }

  Future<ExamResult> _fetchExams(Dio dio) async {
    final (year, term) = getCurrentSchoolTerm();
    final xqm = term * term * 3;

    final data = await _postJw(
      dio,
      '考试',
      '$jwBaseUrl/kwgl/kscx_cxXsksxxIndex.html?doType=query&gnmkdm=N358105',
      data: {
        'xnm': year.toString(),
        'xqm': xqm.toString(),
        '_search': 'false',
        'queryModel.showCount': '100',
        'queryModel.currentPage': '1',
        'queryModel.sortName': '',
        'queryModel.sortOrder': 'asc',
        'time': '0',
      },
    );
    final items = _rows(data['items'], '考试');

    if (items.isEmpty) {
      return ExamResult(exams: []);
    }

    final exams = items.map((i) {
      final credit = i['xf'];
      String creditStr;
      if (credit is num) {
        creditStr = credit == credit.toInt()
            ? credit.toInt().toString()
            : '$credit';
      } else {
        creditStr = credit?.toString() ?? '';
      }

      return ExamItem(
        courseId: (i['kch'] ?? '') as String,
        title: (i['kcmc'] ?? '') as String,
        time: (i['kssj'] ?? '') as String,
        location: (i['cdmc'] ?? '') as String,
        campus: (i['cdxqmc'] ?? '') as String,
        seat: (i['zwh'] ?? '') as String,
        examName: (i['ksmc'] ?? '') as String,
        teacher: (i['jsxx'] ?? '') as String,
        className: (i['jxbmc'] ?? '') as String,
        college: (i['kkxy'] ?? '') as String,
        credit: creditStr,
        examType: (i['ksfs'] ?? '') as String,
        note: (i['bz1'] ?? '') as String,
        isResit: '${i['cxbj'] ?? ''}' != '否',
      );
    }).toList();

    return ExamResult(
      studentId: (items.first['xh'] ?? '') as String?,
      studentName: (items.first['xm'] ?? '') as String?,
      exams: exams,
    );
  }

  Future<GradeResult> _fetchGrades(Dio dio) async {
    await dio.get(
      '$jwBaseUrl/cjcx/cjcx_cxDgXscj.html?gnmkdm=N305005',
      options: Options(responseType: ResponseType.plain),
    );

    final data = await _postJw(
      dio,
      '成绩',
      '$jwBaseUrl/cjcx/cjcx_cxDgXscj.html?doType=query&gnmkdm=N305005',
      data: {
        'xnm': '',
        'xqm': '',
        '_search': 'false',
        'queryModel.showCount': '500',
        'queryModel.currentPage': '1',
        'queryModel.sortName': '',
        'queryModel.sortOrder': 'asc',
        'time': '0',
      },
    );
    final items = _rows(data['items'], '成绩');

    final grades = <GradeItem>[];

    for (final i in items) {
      final year = (i['xnmmc'] ?? '') as String;
      final term = (i['xqmmc'] ?? '') as String;
      final credit = i['xf'];
      final jd = i['jd'];

      grades.add(
        GradeItem(
          name: (i['kcmc'] ?? '') as String,
          courseCode: '${i['kch'] ?? i['kch_id'] ?? ''}',
          department: '${i['kkbmmc'] ?? i['kkbm'] ?? ''}',
          score: '${i['cj'] ?? ''}',
          credit: (credit is num)
              ? credit.toDouble()
              : double.tryParse('$credit') ?? 0,
          gradePoint: (jd is num) ? jd.toDouble() : double.tryParse('$jd') ?? 0,
          type: (i['kcxzmc'] ?? '') as String,
          category: (i['kclbmc'] ?? '') as String,
          teacher: (i['jsxm'] ?? '') as String,
          examMethod: (i['khfsmc'] ?? '') as String,
          year: year,
          term: term,
          hours: _firstGradeValue(i, const ['zxs', 'rwzxs', 'xs']),
          maxScore: _firstGradeValue(i, const ['bfzcj', 'zgcj']),
          makeup: _firstGradeValue(i, const ['bksf', 'bkcj']),
          retake: _firstGradeValue(i, const ['cxbj', 'cxsj']),
          suggestedYear: _firstGradeValue(i, const ['jxnj', 'jxn']),
          suggestedTerm: _firstGradeValue(i, const ['jxq', 'jxqm']),
        ),
      );
    }

    return GradeResult(grades: grades);
  }

  static String _firstGradeValue(Map<String, dynamic> item, List<String> keys) {
    for (final key in keys) {
      final value = item[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  Future<AcademicStatus> _fetchAcademicStatus(Dio dio) async {
    final resp = await dio.get(
      '$jwBaseUrl/xsxy/xsxyqk_cxXsxyqkIndex.html?gnmkdm=N105515&layout=default',
      options: Options(responseType: ResponseType.plain),
    );

    _checkJwResponse(resp, '学业情况');
    final body = resp.data.toString();

    final gpaMatch = RegExp(r'GPA）：\s*<font[^>]*>\s*([\d.]+)').firstMatch(body);
    final gpaText = _stripHtml(body);
    final gpa =
        double.tryParse(
          gpaMatch?.group(1) ??
              RegExp(r'GPA）?：?\s*([\d.]+)').firstMatch(gpaText)?.group(1) ??
              '',
        ) ??
        0;

    final totalMatch = RegExp(
      r"title1[^>]*>[^<]*<br\s*/?>\s*最低毕业学分[：:]([\d.]+).*?已获得总学分[：:]([\d.]+)",
    ).firstMatch(body);
    final totalText = _stripHtml(body);
    final totalTextMatch = RegExp(
      r'最低毕业学分\s*[：:]?\s*([\d.]+).*?已获得总学分\s*[：:]?\s*([\d.]+)',
      dotAll: true,
    ).firstMatch(totalText);
    final totalRequired =
        double.tryParse(
          totalMatch?.group(1) ?? totalTextMatch?.group(1) ?? '',
        ) ??
        0;
    final totalEarned =
        double.tryParse(
          totalMatch?.group(2) ?? totalTextMatch?.group(2) ?? '',
        ) ??
        0;

    // The template embeds these tags in JavaScript on some deployments and
    // emits real HTML on others. Parse tag attributes independently of quote
    // style; `liX` and `pX` share the same X identifier.
    final parents = <String, String>{};
    final sourceIds = <String, String>{};
    final sourceModes = <String, String>{};
    final liPattern = RegExp(r'<li\b[^>]*>', caseSensitive: false);
    for (final match in liPattern.allMatches(body)) {
      final attrs = _parseAcademicAttributes(match.group(0)!);
      final id = _academicId(attrs['id'], 'li');
      if (id == null) continue;
      parents[id] = _academicParentId(attrs['fxfyqjd_id']);
    }

    final titlePattern = RegExp(
      r'''<div\b[^>]*class\s*=\s*["']title["'][^>]*xfyqjd_id\s*=\s*["']([^"']+)["'][^>]*jdkcsx\s*=\s*["']([^"']*)["'][^>]*>[\s\S]*?<p\b[^>]*id\s*=\s*["']p([^"']+)["']''',
      caseSensitive: false,
    );
    for (final match in titlePattern.allMatches(body)) {
      sourceIds[match.group(3)!] = match.group(1)!;
      sourceModes[match.group(3)!] = match.group(2)!;
      sourceModes[match.group(1)!] = match.group(2)!;
    }

    final byId = <String, AcademicCategory>{};
    final pPattern = RegExp(r'<p\b[^>]*>', caseSensitive: false);
    for (final match in pPattern.allMatches(body)) {
      final attrs = _parseAcademicAttributes(match.group(0)!);
      final classes = attrs['class']?.split(RegExp(r'\s+')) ?? const <String>[];
      if (!classes.any((value) => value.toLowerCase() == 'title1')) continue;
      final id = _academicId(attrs['id'], 'p');
      if (id == null || !parents.containsKey(id)) continue;
      final close = body.indexOf('</p', match.end);
      final rawContent = body.substring(
        match.end,
        close < 0 ? body.length : close,
      );
      final name = _academicName(rawContent);
      if (name.isEmpty) continue;
      final yxxf = double.tryParse(attrs['yxxf'] ?? '') ?? 0;
      final yqzdxf = double.tryParse(attrs['yqzdxf'] ?? '') ?? 0;
      byId[id] = AcademicCategory(
        name: name,
        reqCredits: yqzdxf,
        earnedCredits: yxxf,
        missingCredits: (yqzdxf - yxxf).clamp(0.0, double.infinity).toDouble(),
        completed: attrs['sftg'] == '1',
      );
    }

    if (byId.isEmpty) {
      final legacy = _parseLegacyAcademicCategories(
        body,
        totalRequired: totalRequired,
        totalEarned: totalEarned,
      );
      if (legacy.isNotEmpty) {
        return AcademicStatus(
          gpa: gpa,
          totalRequired: totalRequired,
          totalEarned: totalEarned,
          categories: legacy,
        );
      }
    }

    // Some versions emit a p before its li. Keep only nodes with a valid
    // matching li, then rebuild the hierarchy from the parent identifiers.
    final childrenIds = <String, List<String>>{};
    final rootIds = <String>[];
    for (final id in byId.keys) {
      final parentId = parents[id] ?? '';
      if (parentId.isNotEmpty && byId.containsKey(parentId)) {
        childrenIds.putIfAbsent(parentId, () => []).add(id);
      } else {
        rootIds.add(id);
      }
    }

    AcademicCategory buildTree(String id, Set<String> path) {
      final node = byId[id]!;
      // A malformed server response must not recurse forever.
      if (!path.add(id)) return node;
      final kids = (childrenIds[id] ?? const <String>[])
          .map((childId) => buildTree(childId, {...path}))
          .toList();
      return AcademicCategory(
        name: node.name,
        reqCredits: node.reqCredits,
        earnedCredits: node.earnedCredits,
        missingCredits: node.missingCredits,
        isDirectory: kids.isNotEmpty,
        completed: node.completed,
        children: kids,
        sourceId: sourceIds[id] ?? id,
      );
    }

    var categories = rootIds.map((id) => buildTree(id, <String>{})).toList();

    // If the server adds one transparent wrapper (for example, a major),
    // present its actual categories at the top level.
    if (categories.length == 1 && categories.first.children.isNotEmpty) {
      categories = categories.first.children;
    }

    final studentKey =
        RegExp(
          r'''<input\b[^>]*name\s*=\s*["']xh_id["'][^>]*value\s*=\s*["']([^"']+)["']''',
          caseSensitive: false,
        ).firstMatch(body)?.group(1) ??
        RegExp(
          r'''<input\b[^>]*value\s*=\s*["']([^"']+)["'][^>]*name\s*=\s*["']xh_id["']''',
          caseSensitive: false,
        ).firstMatch(body)?.group(1);
    if (studentKey != null) {
      categories = await _attachAcademicCourses(
        dio,
        categories,
        sourceModes: sourceModes,
        studentKey: studentKey,
      );
    }

    return AcademicStatus(
      gpa: gpa,
      totalRequired: totalRequired,
      totalEarned: totalEarned,
      categories: categories,
    );
  }

  Future<List<AcademicCategory>> _attachAcademicCourses(
    Dio dio,
    List<AcademicCategory> categories, {
    required Map<String, String> sourceModes,
    required String studentKey,
  }) async {
    return Future.wait(
      categories.map(
        (category) => _attachAcademicCourseNode(
          dio,
          category,
          sourceModes: sourceModes,
          studentKey: studentKey,
        ),
      ),
    );
  }

  Future<AcademicCategory> _attachAcademicCourseNode(
    Dio dio,
    AcademicCategory category, {
    required Map<String, String> sourceModes,
    required String studentKey,
  }) async {
    final children = await Future.wait(
      category.children.map(
        (child) => _attachAcademicCourseNode(
          dio,
          child,
          sourceModes: sourceModes,
          studentKey: studentKey,
        ),
      ),
    );
    final isOtherCourses = category.sourceId == 'qtkcxfyq';
    if (children.isNotEmpty ||
        (category.reqCredits <= 0 && !isOtherCourses) ||
        category.sourceId.isEmpty ||
        category.sourceId == 'zgzsxx') {
      return _copyAcademicCategory(category, children: children);
    }

    try {
      final endpoint = sourceModes[category.sourceId] == '2'
          ? 'xsxyqk_cxJxzxjhxfyqFKcxx.html'
          : 'xsxyqk_cxJxzxjhxfyqKcxx.html';
      final response = await dio.post(
        '$jwBaseUrl/xsxy/$endpoint',
        data: {'xfyqjd_id': category.sourceId, 'xh_id': studentKey},
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final raw = response.data;
      final decoded = raw is String ? jsonDecode(raw) : raw;
      final items = decoded is List ? decoded : const [];
      final courses = [
        for (final item in items)
          if (item is Map) AcademicCourse.fromJson(_academicCourseJson(item)),
      ];
      return _copyAcademicCategory(
        category,
        children: children,
        courses: courses,
      );
    } catch (_) {
      return _copyAcademicCategory(category, children: children);
    }
  }

  AcademicCategory _copyAcademicCategory(
    AcademicCategory category, {
    required List<AcademicCategory> children,
    List<AcademicCourse>? courses,
  }) => AcademicCategory(
    name: category.name,
    reqCredits: category.reqCredits,
    earnedCredits: category.earnedCredits,
    missingCredits: category.missingCredits,
    isDirectory: children.isNotEmpty,
    completed: category.completed,
    children: children,
    sourceId: category.sourceId,
    courses: courses ?? category.courses,
  );

  Map<String, dynamic> _academicCourseJson(Map item) => {
    'studyStatus': item['XDZT'],
    'academicYear': item['XNMC'],
    'term': item['XQMMC'],
    'courseCode': item['KCH'],
    'name': item['KCMC'],
    // URP 教务系统原始列名就是 XSXXXX（学时），不是占位符。
    'hours': item['XSXXXX'],
    'nature': item['KCXZMC'],
    'credit': item['XF'],
    'category': item['KCLBMC'],
    'maxScore': item['MAXCJ'],
    'gradePoint': item['JD'],
    'score': item['CJ'],
    'makeup': item['MBKCJ'] ?? item['CXCJ1'],
    'retake': item['MCXCJ'] ?? item['CXCJ2'],
    'suggestedYear': item['JYXDXNMC'],
    'suggestedTerm': item['JYXDXQMC'],
    'importance': item['KCZYXXS'],
  };

  static String? _academicId(String? raw, String prefix) {
    if (raw == null ||
        !raw.toLowerCase().startsWith(prefix.toLowerCase()) ||
        raw.length == prefix.length) {
      return null;
    }
    final id = raw.substring(prefix.length);
    return RegExp(r'^[A-Za-z0-9]+$').hasMatch(id) ? id : null;
  }

  static String _academicParentId(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.startsWith('li') && value.length > 2) return value.substring(2);
    if (value.startsWith('p') && value.length > 1) return value.substring(1);
    return value;
  }

  static String _academicName(String markup) {
    final firstPart = markup
        .split(RegExp(r'&nbsp;|&#160;|\u00a0', caseSensitive: false))
        .first;
    final fragment = html_parser.parseFragment('<span>$firstPart</span>');
    final element = fragment.querySelector('span');
    if (element == null) return _cleanAcademicName(firstPart);

    final text = StringBuffer();
    bool append(html_dom.Node node) {
      if (node is html_dom.Element && node.localName == 'br') return false;
      if (node is html_dom.Text) {
        text.write(node.text);
      } else if (node is html_dom.Element) {
        for (final child in node.nodes) {
          if (!append(child)) return false;
        }
      }
      return true;
    }

    for (final node in element.nodes) {
      if (!append(node)) break;
    }
    return _cleanAcademicName(text.toString());
  }

  static Map<String, String> _parseAcademicAttributes(String tag) {
    final attributes = <String, String>{};
    final pattern = RegExp(
      r'''([A-Za-z_:][A-Za-z0-9_.:-]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))''',
    );
    for (final match in pattern.allMatches(tag)) {
      final key = match.group(1)!.toLowerCase();
      attributes[key] =
          match.group(2) ?? match.group(3) ?? match.group(4) ?? '';
    }
    return attributes;
  }

  static List<AcademicCategory> _parseLegacyAcademicCategories(
    String body, {
    required double totalRequired,
    required double totalEarned,
  }) {
    final pattern = RegExp(
      r'"([^"\r\n]+?)&nbsp;"[^:]+yqxf[^:]+:([\d.]+)[^:]+hdxf[^:]+:([\d.]+)[^:]+whdxf[^:]+:([\d.]+)',
    );
    final seen = <String>{};
    final categories = <AcademicCategory>[];
    for (final match in pattern.allMatches(body)) {
      final name = match.group(1)!.trim();
      final req = double.tryParse(match.group(2)!) ?? 0;
      final earned = double.tryParse(match.group(3)!) ?? 0;
      final missing = double.tryParse(match.group(4)!) ?? 0;
      if (name.isEmpty || name.contains(':')) continue;
      if (req == totalRequired && earned == totalEarned) continue;
      if (seen.add('$name|$req')) {
        categories.add(
          AcademicCategory(
            name: name,
            reqCredits: req,
            earnedCredits: earned,
            missingCredits: missing,
          ),
        );
      }
    }
    return categories;
  }

  static String _stripHtml(String value) => value
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll(RegExp(r'\\[rn]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static String _cleanAcademicName(String value) {
    var cleaned = value.replaceAll('\u00a0', ' ').trim();
    // A few server templates concatenate the label as `"foo" + "bar"`.
    cleaned = cleaned.replaceAll(RegExp(r'''["']\s*\+\s*["']'''), '');
    cleaned = cleaned.replaceAll('" +', '').replaceAll("' +", '');
    cleaned = cleaned.replaceAll('"', '').replaceAll("'", '').trim();
    return cleaned;
  }

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    return int.tryParse(value.toString());
  }
}
