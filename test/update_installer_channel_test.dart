import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/update_manifest.dart';
import 'package:traccar_client/update_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const info = MethodChannel('zalgps/update_info');
  const installer = MethodChannel('zalgps/update_installer');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final manifest = UpdateManifest.parse(<String, dynamic>{
    'schema': 1,
    'applicationId': 'org.traccar.client',
    'certificateSha256': UpdateManifest.certificate,
    'version': '10.2.0-beta.6',
    'versionCode': 164,
    'sha256': List.filled(64, 'a').join(),
    'size': 70000000,
    'apkUrl': 'https://github.com/minhtuancn/traccar-client/releases/download/v10.2.0-beta.6/zalgps-10.2.0-beta.6.apk',
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(info, null);
    messenger.setMockMethodCallHandler(installer, null);
  });

  test('reads native version code; missing or invalid build fails closed', () async {
    for (final value in <int?>[163, 164, null, 0, -1]) {
      messenger.setMockMethodCallHandler(info, (call) async {
        expect(call.method, 'versionCode');
        return value;
      });
      if (value == null || value <= 0) {
        await expectLater(UpdateService.currentBuild(), throwsStateError);
      } else {
        expect(await UpdateService.currentBuild(), value);
      }
    }
  });

  test('prepare passes only pinned manifest metadata, no automatic install', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(installer, (call) async {
      calls.add(call);
      return null;
    });
    await UpdateService.prepare(manifest);
    expect(calls.map((c) => c.method), ['prepare']);
    expect(calls.single.arguments, {
      'version': manifest.version,
      'versionCode': manifest.build,
      'size': manifest.size,
      'sha256': manifest.sha256,
    });
    await UpdateService.discard();
    expect(calls.map((c) => c.method), ['prepare', 'discard']);
  });

  test('installer handoff requires a separate explicit invocation', () async {
    final methods = <String>[];
    messenger.setMockMethodCallHandler(installer, (call) async {
      methods.add(call.method);
      return null;
    });
    await UpdateService.prepare(manifest);
    expect(methods, ['prepare']);
    await UpdateService.installPrepared();
    expect(methods, ['prepare', 'installPrepared']);
  });

  test('native verification and permission failures are propagated', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(installer, (call) async {
      calls.add(call.method);
      throw PlatformException(code: call.method == 'prepare'
          ? 'verification_failed' : 'install_permission');
    });
    await expectLater(UpdateService.prepare(manifest),
        throwsA(isA<PlatformException>().having((e) => e.code, 'code', 'verification_failed')));
    expect(calls, ['prepare']);
    await expectLater(UpdateService.installPrepared(),
        throwsA(isA<PlatformException>().having((e) => e.code, 'code', 'install_permission')));
    expect(calls, ['prepare', 'installPrepared']);
  });
}
