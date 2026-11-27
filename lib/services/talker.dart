import 'package:flutter/foundation.dart';
import 'package:talker/talker.dart';

/// Local console logging for development builds.
final talker = Talker(
  settings: TalkerSettings(enabled: kDebugMode, useHistory: false),
);
