part of 'caldav.dart';

extension _DavXml on XmlElement {
  Iterable<XmlElement> named(String name) =>
      childElements.where((e) => e.name.local == name);
  XmlElement? child(String name) => named(name).firstOrNull;
  String textOf(String name) => child(name)?.innerText.trim() ?? '';

  int get status {
    final line = textOf('status');
    if (line.isEmpty) return 200;
    final match = _DavItem.statusCode.firstMatch(line);
    return match == null ? 500 : int.parse(match[1]!);
  }
}

class _DavItem {
  _DavItem(this.href, this.props);
  final String href;
  final List<XmlElement> props;
  static final statusCode = RegExp(
    r'^(?:HTTP/\S+\s+)?(\d{3})(?:\s|$)',
    caseSensitive: false,
  );

  static Iterable<_DavItem> parse(String xml, {bool report = false}) sync* {
    for (final item in DavAccount.responses(xml)) {
      final status = item.status;
      if (status < 200 || status >= 300) {
        if (report && status != 404 || status == 401) {
          throw NetworkStatus(status);
        }
        continue;
      }
      final props = <XmlElement>[];
      for (final group in item.named('propstat')) {
        final code = group.status;
        final prop = group.child('prop');
        if (code == 401 ||
            report &&
                code != 404 &&
                (code < 200 || code >= 300) &&
                prop?.child('calendar-data') != null) {
          throw NetworkStatus(code);
        }
        if (code >= 200 && code < 300 && prop != null) {
          props.addAll(prop.childElements);
        }
      }
      yield _DavItem(item.textOf('href'), props);
    }
  }

  XmlElement? prop(String name) =>
      props.where((e) => e.name.local == name).firstOrNull;
  Iterable<String> links(String field) sync* {
    for (final p in props.where((p) => p.name.local == field)) {
      for (final href in p.named('href')) {
        final value = href.innerText.trim();
        if (value.isNotEmpty && value != 'unauthenticated') yield value;
      }
    }
  }

  bool get calendar {
    if (prop('resourcetype')?.child('calendar') == null) return false;
    final types = prop('supported-calendar-component-set')?.named('comp');
    return types == null ||
        types.isEmpty ||
        types.any((e) => e.getAttribute('name')?.toUpperCase() == 'VEVENT');
  }

  CalDavCalendar describe(Uri url) {
    final title = prop('displayname')?.innerText.trim() ?? '';
    final fallback =
        url.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? url.host;
    final color = prop('calendar-color')?.innerText.trim();
    final rgb = color == null
        ? null
        : RegExp(r'^#([\da-fA-F]{6})(?:[\da-fA-F]{2})?$').firstMatch(color)?[1];
    return CalDavCalendar(
      url,
      limited(title.isEmpty ? fallback : title, 150),
      rgb == null ? null : 0xff000000 | int.parse(rgb, radix: 16),
    );
  }

  static String documents(String xml) {
    final records = <String>{};
    for (final item in parse(xml, report: true)) {
      final calendar = item.prop('calendar-data')?.innerText.trim();
      if (calendar == null || calendar.isEmpty) {
        // A directory can include the collection itself. A listed event
        // without data would make a previously imported class disappear.
        if (item.prop('getetag') != null &&
            item.prop('resourcetype')?.child('collection') == null) {
          throw const FormatException('服务器不支持读取日历事件');
        }
        continue;
      }
      if (!calendar.startsWith('BEGIN:VCALENDAR') ||
          !calendar.endsWith('END:VCALENDAR')) {
        throw const FormatException('服务返回了无效的 DAV 数据');
      }
      if (calendar.contains('BEGIN:VEVENT')) records.add(calendar);
    }
    if (records.isEmpty) throw const FormatException('所选日历在学期范围内没有可导入的日程');
    return records.join('\r\n');
  }
}

List<_DavItem> _directory(String raw) => _DavItem.parse(raw).toList();
