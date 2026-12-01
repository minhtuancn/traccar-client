import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:traccar_client/l10n/app_localizations.dart';
import 'package:traccar_client/preferences.dart';

import 'admin_authorization.dart';
import 'local_password_store.dart';
import 'credential_verifier_store.dart';

class PasswordService {
  static const _secureStorage = FlutterSecureStorage();
  static const _key = 'zalgps_local_admin_password_v1';
  static const _verifierKey = 'zalgps_local_admin_verifier_v2';
  static final _clock = Stopwatch()..start();
  static final _limiter = PasswordAttemptLimiter(now: () => _clock.elapsed);
  static bool _busy = false;
  static final _authorization = AdminAuthorization(now: () => _clock.elapsed);

  static void updateLifecycle(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _authorization.setForeground(true);
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _authorization.setForeground(false);
    }
  }

  static Future<AdminGrant?> authorize(BuildContext context, AdminScope scope) async {
    final generation = _authorization.generation;
    if (!_authorization.foreground || !await authenticate(context) ||
        !context.mounted) return null;
    return _authorization.issue(scope, authenticatedGeneration: generation);
  }

  static bool valid(AdminGrant? grant, AdminScope scope) =>
      _authorization.valid(grant, scope);

  static void require(AdminGrant grant, AdminScope scope, {bool consume = false}) =>
      _authorization.require(grant, scope, consume: consume);

  static void revoke(AdminGrant? grant) => _authorization.revoke(grant);

  static final _legacy = LocalPasswordStore(
    readSecure: () => _secureStorage.read(key: _key),
    writeSecure: (value) => _secureStorage.write(key: _key, value: value),
    readRecordExpected: () async {
      await Preferences.instance.reloadCache();
      final marker = Preferences.instance.get(Preferences.credentialRecordExpected);
      if (marker == null) return false;
      if (marker != true) throw StateError('Invalid credential record marker');
      return true;
    },
    markRecordExpected: () => Preferences.instance.setBool(
        Preferences.credentialRecordExpected, true),
    readLegacySecure: () => _secureStorage.read(key: Preferences.password),
    removeLegacySecure: () => _secureStorage.delete(key: Preferences.password),
    readLegacyPlain: () async {
      await Preferences.instance.reloadCache();
      return Preferences.instance.getString(Preferences.password);
    },
    removeLegacyPlain: () async {
      await Preferences.instance.remove(Preferences.password);
      await Preferences.instance.reloadCache();
      if (Preferences.instance.getString(Preferences.password) != null) {
        throw StateError('Legacy credential removal failed');
      }
    },
  );

  static final _store = CredentialVerifierStore(
    legacy: _legacy,
    readVerifier: () => _secureStorage.read(key: _verifierKey),
    writeVerifier: (value) => _secureStorage.write(key: _verifierKey, value: value),
    removeOldSecure: () => _secureStorage.delete(key: _key),
    readExpected: () async {
      await Preferences.instance.reloadCache();
      final marker = Preferences.instance.get(Preferences.credentialVerifierExpected);
      if (marker == null) return false;
      if (marker != true) throw StateError('Invalid verifier marker');
      return true;
    },
    markExpected: () => Preferences.instance.setBool(
        Preferences.credentialVerifierExpected, true),
  );

  static Future<void> migrate() async {
    if (_busy) throw StateError('Authentication busy');
    _busy = true;
    try {
      await _store.migrateAndRead();
    } finally {
      _busy = false;
    }
  }

  static void _notice(BuildContext context, String message) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  static Future<bool> authenticate(BuildContext context) async {
    if (_busy || !context.mounted || !_authorization.foreground) return false;
    final generation = _authorization.generation;
    final strings = AppLocalizations.of(context)!;
    if (_limiter.blocked) {
      _notice(context, strings.securityRetryLater);
      return false;
    }
    _busy = true;
    try {
      final stored = await _store.migrateAndRead();
      if (!context.mounted || generation != _authorization.generation) return false;
      if (stored == null || stored.disabled) return true;
      var entered = '';
      final submitted = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          content: TextField(
            onChanged: (value) => entered = value,
            autofocus: true,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(labelText: strings.passwordLabel),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(strings.cancelButton),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, entered),
              child: Text(strings.okButton),
            ),
          ],
        ),
      );
      if (submitted == null || !context.mounted ||
          generation != _authorization.generation) return false;
      final matched = await stored.matches(submitted);
      if (!context.mounted || generation != _authorization.generation) return false;
      if (!matched) {
        _limiter.failed();
        _notice(context, _limiter.blocked ? strings.securityRetryLater : strings.passwordError);
        return false;
      }
      _limiter.succeeded();
      return true;
    } catch (_) {
      _notice(context, strings.securityUnavailable);
      return false;
    } finally {
      _busy = false;
    }
  }

  /// Only called from the explicitly authenticated local settings flow.
  static Future<void> setPassword(String password, {required AdminGrant grant}) async {
    if (_busy) throw StateError('Authentication busy');
    require(grant, AdminScope.password, consume: true);
    _authorization.revokeAll();
    _busy = true;
    try {
      await _store.replace(password);
      _limiter.succeeded();
    } finally {
      _busy = false;
    }
  }
}
