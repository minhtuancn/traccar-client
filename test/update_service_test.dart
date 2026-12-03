import 'package:flutter_test/flutter_test.dart';
import 'package:traccar_client/update_service.dart';

void main() {
  const prefix = 'https://github.com/minhtuancn/traccar-client/releases/download/v10.2.0-beta.6/';
  final release = <String, dynamic>{
    'draft': false, 'prerelease': true, 'published_at': '2026-11-28T00:00:00Z',
    'tag_name': 'v10.2.0-beta.6',
    'assets': [
      {'name': 'zalgps-10.2.0-beta.6.update.json', 'browser_download_url': '${prefix}zalgps-10.2.0-beta.6.update.json', 'size': 400},
      {'name': 'zalgps-10.2.0-beta.6.apk', 'browser_download_url': '${prefix}zalgps-10.2.0-beta.6.apk', 'size': 70000000, 'digest': 'sha256:${List.filled(64, 'a').join()}'},
    ],
  };
  test('only published official beta assets qualify', () {
    expect(UpdateService.candidate(release), isNotNull);
    expect(UpdateService.candidate({...release, 'draft': true}), isNull);
    expect(UpdateService.candidate({...release, 'prerelease': false}), isNull);
    expect(UpdateService.candidate({...release, 'assets': []}), isNull);
    expect(UpdateService.candidate({...release, 'tag_name': 'v10.2.0'}), isNull);
  });
  test('ambiguous assets and inconsistent metadata are rejected', () {
    final assets = release['assets'] as List<dynamic>;
    expect(UpdateService.candidate({...release, 'assets': [...assets, assets[0]]}), isNull);
    expect(UpdateService.candidate({...release, 'assets': [...assets, assets[1]]}), isNull);
    final meta = assets[0] as Map<String, dynamic>;
    final apk = assets[1] as Map<String, dynamic>;
    for (final changed in <Map<String, dynamic>>[
      {...apk, 'size': 0},
      {...apk, 'size': 200 * 1024 * 1024 + 1},
      {...apk, 'size': '70000000'},
      {...apk, 'digest': 'sha256:bad'},
      {...apk, 'browser_download_url': 'https://example.invalid/app.apk'},
    ]) {
      expect(UpdateService.candidate({...release, 'assets': [meta, changed]}), isNull);
    }
    for (final changed in <Map<String, dynamic>>[
      {...meta, 'size': 8193},
      {...meta, 'browser_download_url': 'https://example.invalid/update.json'},
    ]) {
      expect(UpdateService.candidate({...release, 'assets': [changed, apk]}), isNull);
    }
    expect(UpdateService.candidate({...release, 'published_at': null}), isNull);
  });
  test('redirects must use exact official HTTPS asset hosts', () {
    expect(UpdateService.trustedAssetRedirect(Uri.parse('https://release-assets.githubusercontent.com/path')), isTrue);
    for (final url in ['http://release-assets.githubusercontent.com/path', 'https://release-assets.githubusercontent.com.evil.test/', 'https://user@release-assets.githubusercontent.com/path', 'https://example.org/']) {
      expect(UpdateService.trustedAssetRedirect(Uri.parse(url)), isFalse);
    }
  });
}
