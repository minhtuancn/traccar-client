import 'dart:io';

import 'package:flutter/services.dart';

enum ConfigJournalStatus {
  absent,
  empty,
  pending,
  unknown;

  static ConfigJournalStatus parse(Object? raw) => switch (raw) {
    'absent' => absent,
    'empty' => empty,
    'pending' => pending,
    _ => unknown,
  };

  static Future<ConfigJournalStatus> read() async {
    if (!Platform.isAndroid) return unknown;
    try {
      final raw = await const MethodChannel('traccar_client/enhanced_tracking')
          .invokeMethod<Object?>('getJournalStatus');
      return parse(raw);
    } catch (_) {
      return unknown;
    }
  }
}
