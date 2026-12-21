import 'dart:convert';

/// Accept both decoded objects and JSON served with a text content type.
Map<String, dynamic>? tryDecodeJsonObject(Object? value) {
  if (value is String) {
    try {
      value = jsonDecode(value.trim());
      // Some gateways wrap the object in a JSON string. Unwrap at most once.
      if (value is String && value.trimLeft().startsWith('{')) {
        value = jsonDecode(value.trim());
      }
    } on FormatException {
      return null;
    }
  }
  return value is Map<String, dynamic> ? value : null;
}
