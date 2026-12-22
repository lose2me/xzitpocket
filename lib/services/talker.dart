import 'package:talker_dio_logger/talker_dio_logger.dart';
import 'package:talker_flutter/talker_flutter.dart';

/// Application-wide Talker instance used by the UI, services, and Dio.
///
/// Local history only. Sharing is initiated manually from the Talker screen.
final talker = TalkerFlutter.init(
  settings: TalkerSettings(
    enabled: true,
    useHistory: true,
    useConsoleLogs: false,
    maxHistoryItems: 5000,
  ),
);

final talkerDioLogger = TalkerDioLogger(
  talker: talker,
  settings: TalkerDioLoggerSettings(
    printRequestData: false,
    printResponseData: false,
    printResponseMessage: false,
    printResponseTime: true,
    printErrorData: false,
    printErrorHeaders: false,
    printErrorMessage: false,
    requestFilter: (request) => _safeUrl(request.uri),
    responseFilter: (response) => _safeUrl(response.requestOptions.uri),
    errorFilter: (error) {
      final request = error.requestOptions;
      final uri = request.uri;
      if (_safeUrl(uri)) return true;
      // Keep the failing service and error type, never the ticket or SSO code.
      talker.error(
        '[${request.method}] ${uri.host}:${uri.port} ${error.type.name}'
        '${error.response == null ? '' : ' HTTP ${error.response?.statusCode}'}',
      );
      return false;
    },
  ),
);

bool _safeUrl(Uri uri) =>
    !uri.hasQuery &&
    !uri.hasFragment &&
    uri.userInfo.isEmpty &&
    !uri.path.contains('/tickets/');
