import 'dart:io';

import 'package:flutter/services.dart';

import 'client_policy.dart';

class ClientPolicyService {
  static const _channel = MethodChannel('zalgps/device_info');

  /// Always query the OS at the edit boundary; do not cache an unlocked state.
  static Future<ClientPolicy> read() async {
    if (!Platform.isAndroid) return ClientPolicy.unsupported();
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>(
        'configurationPolicy',
      ).timeout(const Duration(seconds: 5));
      return ClientPolicy.parse(raw);
    } catch (_) {
      return ClientPolicy.unavailable();
    }
  }

  static Future<void> requireFields(Iterable<String> keys) async {
    (await read()).require(keys);
  }
}
