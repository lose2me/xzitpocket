part of 'directory.dart';

/// The published index only uses varints and UTF-8 length-delimited fields.
/// Share one backing buffer and constrain each child to its own message.
class _Proto {
  _Proto(this.data);
  final Uint8List data;
  int pos = 0;
  bool get more => pos < data.length;
  Never _invalid() => throw const FormatException('教务索引损坏');

  int _number() {
    var result = 0;
    for (var shift = 0; shift <= 63 && more; shift += 7) {
      final b = data[pos++];
      if (shift == 63 && b > 1) _invalid();
      result |= (b & 127) << shift;
      if (b < 128) return result;
    }
    _invalid();
  }

  Uint8List _take(int n) {
    if (n < 0 || n > data.length - pos || n > 8 * 1024 * 1024) _invalid();
    final start = pos;
    pos += n;
    return Uint8List.sublistView(data, start, pos);
  }

  _Proto _message() => _Proto(_take(_number()));
  String _text() => utf8.decode(_take(_number())).trim();

  void _skip(int tag) {
    if (tag < 8 || tag > 0xffffffff) _invalid();
    switch (tag & 7) {
      case 0:
        _number();
      case 1:
        _take(8);
      case 2:
        _take(_number());
      case 5:
        _take(4);
      default:
        _invalid();
    }
  }

  SchoolIndex index() {
    var version = '', protocol = 0;
    final schools = <School>[];
    while (more) {
      final tag = _number();
      switch (tag) {
        case 8:
          protocol = _number();
        case 18:
          version = _text();
        case 26:
          schools.add(_message()._school());
        default:
          _skip(tag);
      }
    }
    if (protocol < 1 || protocol > 2 || version.isEmpty || schools.isEmpty) {
      _invalid();
    }
    return SchoolIndex(version, schools);
  }

  School _school() {
    var id = '', name = '', initial = '', folder = '';
    final adapters = <_Proto>[];
    while (more) {
      final tag = _number();
      switch (tag) {
        case 10:
          id = _text();
        case 18:
          name = catalogText(_text());
        case 26:
          initial = _text();
        case 34:
          folder = _text();
        case 42:
          adapters.add(_message());
        default:
          _skip(tag);
      }
    }
    if (id.isEmpty || name.isEmpty) _invalid();
    final rows = adapters.map((message) => message._adapter(folder));
    return School(id, name, initial, rows.where((row) => row.valid).toList());
  }

  SchoolAdapter _adapter(String folder) {
    var id = '',
        name = '',
        path = '',
        url = '',
        description = '',
        maintainer = '';
    var level = EducationLevel.other;
    while (more) {
      final tag = _number();
      switch (tag) {
        case 10:
          id = _text();
        case 18:
          name = catalogText(_text());
        case 24:
          level = EducationLevel.from(_number());
        case 34:
          path = _text();
        case 42:
          url = _text();
        case 50:
          description = catalogText(_text());
        case 58:
          maintainer = catalogText(_text());
        default:
          _skip(tag);
      }
    }
    return SchoolAdapter(
      id: id,
      name: name.isEmpty ? id : name,
      level: level,
      source: SchoolSource.warehouse,
      path: 'resources/$folder/$path',
      url: url,
      description: description,
      maintainer: maintainer,
    );
  }
}
