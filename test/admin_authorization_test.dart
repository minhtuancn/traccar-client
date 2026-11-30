import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/admin_authorization.dart';
import 'package:traccar_client/configuration_write_gate.dart';

void main() {
  var now = Duration.zero;
  late AdminAuthorization auth;
  setUp(() {
    now = Duration.zero;
    auth = AdminAuthorization(now: () => now);
  });
  test('grant expires at three minutes, without sliding extension', () {
    final grant = auth.issue(AdminScope.settings, authenticatedGeneration: auth.generation)!;
    now += const Duration(minutes: 2, seconds: 59);
    auth.require(grant, AdminScope.settings);
    now += const Duration(seconds: 1);
    expect(() => auth.require(grant, AdminScope.settings), throwsStateError);
  });
  test('wrong scope and independent issuer cannot authorize', () {
    final grant = auth.issue(AdminScope.settings, authenticatedGeneration: auth.generation)!;
    expect(() => auth.require(grant, AdminScope.import), throwsStateError);
    final other = AdminAuthorization(now: () => now);
    expect(other.valid(grant, AdminScope.settings), isFalse);
  });
  test('background invalidates grants and in-flight authentication', () {
    final epoch = auth.generation;
    final grant = auth.issue(AdminScope.settings, authenticatedGeneration: epoch)!;
    auth.setForeground(false);
    expect(auth.valid(grant, AdminScope.settings), isFalse);
    expect(auth.issue(AdminScope.settings, authenticatedGeneration: auth.generation), isNull);
    auth.setForeground(true);
    expect(auth.issue(AdminScope.settings, authenticatedGeneration: epoch), isNull);
    expect(auth.valid(grant, AdminScope.settings), isFalse);
  });
  test('single-use import cannot replay and revokeAll invalidates settings', () {
    final grant = auth.issue(AdminScope.import, authenticatedGeneration: auth.generation)!;
    auth.require(grant, AdminScope.import, consume: true);
    expect(() => auth.require(grant, AdminScope.import), throwsStateError);
    final settings = auth.issue(AdminScope.settings, authenticatedGeneration: auth.generation)!;
    auth.revokeAll();
    expect(auth.valid(settings, AdminScope.settings), isFalse);
  });
  test('leaving settings revokes only its own grant', () {
    final grant = auth.issue(AdminScope.settings, authenticatedGeneration: auth.generation)!;
    final other = auth.issue(AdminScope.password, authenticatedGeneration: auth.generation)!;
    auth.revoke(grant);
    expect(auth.valid(grant, AdminScope.settings), isFalse);
    expect(auth.valid(other, AdminScope.password), isTrue);
  });
  test('expired queued authorization cannot enter a write', () async {
    final gate = ConfigurationWriteGate();
    final waiting = Completer<void>();
    final first = gate.run(() => waiting.future);
    final grant = auth.issue(AdminScope.settings, authenticatedGeneration: auth.generation)!;
    var wrote = false;
    final next = gate.run(() async {
      auth.require(grant, AdminScope.settings);
      wrote = true;
    });
    final rejected = expectLater(next, throwsStateError);
    now += const Duration(minutes: 3);
    waiting.complete();
    await first;
    await rejected;
    expect(wrote, isFalse);
  });
}
