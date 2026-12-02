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
  test('Start and Enrollment grants cannot authorize each other or replay', () {
    final start = auth.issue(AdminScope.start, authenticatedGeneration: auth.generation)!;
    final enroll = auth.issue(AdminScope.enrollment, authenticatedGeneration: auth.generation)!;
    expect(auth.valid(start, AdminScope.enrollment), isFalse);
    expect(auth.valid(enroll, AdminScope.start), isFalse);
    auth.require(start, AdminScope.start, consume: true);
    expect(auth.valid(start, AdminScope.start), isFalse);
    auth.require(enroll, AdminScope.enrollment, consume: true);
    expect(auth.valid(enroll, AdminScope.enrollment), isFalse);
  });
  test('Stop generation invalidates a pending Start or Enrollment', () {
    final generation = auth.generation;
    final start = auth.issue(AdminScope.start, authenticatedGeneration: generation)!;
    final enroll = auth.issue(AdminScope.enrollment, authenticatedGeneration: generation)!;
    auth.revokeAll();
    expect(auth.valid(start, AdminScope.start), isFalse);
    expect(auth.valid(enroll, AdminScope.enrollment), isFalse);
    expect(auth.issue(AdminScope.start, authenticatedGeneration: generation), isNull);
  });
  test('logs authorization is separate from settings, import and password', () {
    final logs = auth.issue(AdminScope.logs, authenticatedGeneration: auth.generation)!;
    expect(auth.valid(logs, AdminScope.logs), isTrue);
    expect(auth.valid(logs, AdminScope.settings), isFalse);
    expect(auth.valid(logs, AdminScope.import), isFalse);
    expect(auth.valid(logs, AdminScope.password), isFalse);
    auth.revokeAll();
    expect(auth.valid(logs, AdminScope.logs), isFalse);
  });
  test('policy details grant does not authorize configuration or technical logs', () {
    final grant = auth.issue(AdminScope.policy, authenticatedGeneration: auth.generation)!;
    expect(auth.valid(grant, AdminScope.policy), isTrue);
    expect(auth.valid(grant, AdminScope.settings), isFalse);
    expect(auth.valid(grant, AdminScope.import), isFalse);
    expect(auth.valid(grant, AdminScope.logs), isFalse);
    auth.revokeAll();
    expect(auth.valid(grant, AdminScope.policy), isFalse);
  });
}
