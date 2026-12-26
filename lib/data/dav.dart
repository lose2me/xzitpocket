import 'dart:convert';
import 'package:xml/xml.dart';

/// Known display text only. Raw XML, server messages and credentials
/// must never enter the error history.
class DavException extends FormatException {
  const DavException(super.message);
}

/// Shared by WebDAV backups and read-only CalDAV imports. DAV hrefs are data,
/// never additional servers on which to try the user's account.
class DavAccount {
  DavAccount(String address, String user, String password)
    : base = validate(address),
      _auth = 'Basic ${base64.encode(utf8.encode('$user:$password'))}' {
    if (user.isEmpty || user.contains(':') || password.isEmpty) {
      throw const DavException('请填写用户名与应用密码');
    }
  }
  final Uri base;
  final String _auth;
  Map<String, String> get headers => {'Authorization': _auth};

  static Uri validate(String value) {
    final url = Uri.tryParse(value.trim());
    if (url == null ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        url.hasQuery ||
        url.hasFragment ||
        url.userInfo.isNotEmpty) {
      throw const DavException('请填写不含账号或查询参数的 HTTPS 地址');
    }
    return url;
  }

  static Iterable<XmlElement> responses(String source) {
    if (source.contains('<!DOCTYPE') || source.contains('<!ENTITY')) {
      throw const DavException('无效的 DAV 响应');
    }
    try {
      final xml = XmlDocument.parse(source);
      if (xml.rootElement.name.local != 'multistatus') {
        throw const DavException('服务未返回 DAV 目录');
      }
      return xml.rootElement.childElements.where(
        (e) => e.name.local == 'response',
      );
    } on XmlException {
      throw const DavException('服务返回了无效的 DAV 数据');
    }
  }
}
