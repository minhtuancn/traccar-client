import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:traccar_client/l10n/app_localizations.dart';
import 'package:traccar_client/preferences.dart';

import 'admin_authorization.dart';
import 'owned_dialog.dart';
import 'local_password_store.dart';
import 'credential_verifier_store.dart';
import 'persistent_password_attempts.dart';

class PasswordService {
  static const _secureStorage = FlutterSecureStorage();
  static const _key = 'zalgps_local_admin_password_v1';
  static const _verifierKey = 'zalgps_local_admin_verifier_v2';
  static final _clock = Stopwatch()..start();
  static const _retryKey = 'zalgps_password_retry_budget_v1';
  static final _limiter = PersistentPasswordAttempts(
    read: () => _secureStorage.read(key: _retryKey),
    write: (value) => _secureStorage.write(key: _retryKey, value: value),
    readExpected: () async {
      await Preferences.instance.reloadCache();
      final marker = Preferences.instance.get(Preferences.passwordRetryExpected);
      if (marker == null) return false;
      if (marker != true) throw StateError('Invalid retry marker');
      return true;
    },
    markExpected: () => Preferences.instance.setBool(
        Preferences.passwordRetryExpected, true),
    wallMillis: () => DateTime.now().millisecondsSinceEpoch,
    monotonicNow: () => _clock.elapsed,
  );
  static bool _busy = false;
  static final _authorization = AdminAuthorization(now: () => _clock.elapsed);
  static final _authorizationChanges = ValueNotifier<int>(0);
  static Listenable get authorizationChanges => _authorizationChanges;

  static Duration remaining(AdminGrant? grant, AdminScope scope) =>
      _authorization.remaining(grant, scope);

  static void _notifyAuthorizationChanged() => _authorizationChanges.value++;

  static void _revokeAll() {
    _authorization.revokeAll();
    _notifyAuthorizationChanged();
  }

  static void updateLifecycle(AppLifecycleState state) {
    final previous = _authorization.generation;
    if (state == AppLifecycleState.resumed) {
      _authorization.setForeground(true);
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _authorization.setForeground(false);
    }
    if (_authorization.generation != previous) _notifyAuthorizationChanged();
  }

  static Future<AdminGrant?> authorize(BuildContext context, AdminScope scope) async {
    final generation = _authorization.generation;
    if (!_authorization.foreground || !await _authenticate(context) ||
        !context.mounted) return null;
    return _authorization.issue(scope, authenticatedGeneration: generation);
  }

  static bool valid(AdminGrant? grant, AdminScope scope) =>
      _authorization.valid(grant, scope);

  static void require(AdminGrant grant, AdminScope scope, {bool consume = false}) {
    _authorization.require(grant, scope, consume: consume);
    if (consume) _notifyAuthorizationChanged();
  }

  static void revoke(AdminGrant? grant) {
    if (grant == null) return;
    _authorization.revoke(grant);
    _notifyAuthorizationChanged();
  }

  static void invalidateForStop() => _revokeAll();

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

  static Future<bool> _authenticate(BuildContext context) async {
    if (_busy || !context.mounted || !_authorization.foreground) return false;
    final generation = _authorization.generation;
    final strings = AppLocalizations.of(context)!;
    _busy = true;
    try {
      final stored = await _store.migrateAndRead();
      if (!context.mounted || generation != _authorization.generation) return false;
      if (stored == null || stored.disabled) return true;
      if (await _limiter.blocked()) {
        _notice(context, strings.securityRetryLater);
        return false;
      }
      if (!context.mounted || generation != _authorization.generation) return false;
      var entered = '';
      final submitted = await showOwnedDialog<String>(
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
      if (!await _limiter.reserve()) {
        _notice(context, strings.securityRetryLater);
        return false;
      }
      if (!context.mounted || generation != _authorization.generation) return false;
      final matched = await stored.matches(submitted);
      if (!context.mounted || generation != _authorization.generation) return false;
      if (!matched) {
        final blocked = await _limiter.blocked();
        _notice(context, blocked ? strings.securityRetryLater : strings.passwordError);
        return false;
      }
      await _limiter.succeeded();
      return context.mounted && generation == _authorization.generation;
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
    _revokeAll();
    _busy = true;
    try {
      // A fresh password must not be enabled with an unusable retry store.
      if (password.isNotEmpty && await _limiter.blocked()) {
        throw StateError('Password retry budget unavailable');
      }
      await _store.replace(password);
    } finally {
      _busy = false;
    }
  }
}
