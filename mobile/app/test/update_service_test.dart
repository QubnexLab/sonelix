import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ytm_mobile/src/update/update_service.dart';

UpdateAsset asset(String name, {int size = 10}) => UpdateAsset(
  name: name,
  url: 'https://github.com/example/$name',
  apiUrl: 'https://api.github.com/repos/example/assets/1',
  id: 1,
  size: size,
);

UpdateRelease release(
  String version, {
  bool prerelease = false,
  bool withApk = true,
  bool withSums = true,
}) {
  return UpdateRelease(
    tag: 'v$version',
    version: version,
    notes: '',
    htmlUrl: 'https://example.invalid/v$version',
    prerelease: prerelease,
    assets: [
      if (withApk) asset('Sonelix-Android-universal.apk'),
      if (withSums) asset('SHA256SUMS.txt'),
    ],
  );
}

void main() {
  test('isNewer compares semantic versions and build numbers', () {
    expect(UpdateService.isNewer('1.1.5', '1.1.4'), isTrue);
    expect(UpdateService.isNewer('1.2.0', '1.1.9'), isTrue);
    expect(UpdateService.isNewer('2.0.0', '1.9.9'), isTrue);
    expect(UpdateService.isNewer('1.1.4', '1.1.4'), isFalse);
    expect(UpdateService.isNewer('1.1.3', '1.1.4'), isFalse);
    expect(UpdateService.isNewer('1.1.5+10', '1.1.5+9'), isTrue);
    expect(UpdateService.isNewer('1.1.5+9', '1.1.5+9'), isFalse);
    expect(UpdateService.isNewer('1.1.5', '1.1.5+9'), isFalse);
    expect(UpdateService.isNewer('1.1.7+12', '1.1.7+11'), isTrue);
  });

  test('requiredVersionCode blocks downgrades and honors a release build', () {
    expect(UpdateService.requiredVersionCode('1.1.7', 10), 11);
    expect(UpdateService.requiredVersionCode('1.1.7+12', 10), 12);
    expect(UpdateService.requiredVersionCode('1.1.7+11', 10), 11);
    expect(UpdateService.requiredVersionCode('1.1.7+4', 10), 11);
  });

  test('parseSha256SumFile finds matching asset hash', () {
    final good = 'a' * 64;
    final sum = '$good  Sonelix-Android-universal.apk\n';
    expect(
      UpdateService.parseSha256SumFile(sum, 'Sonelix-Android-universal.apk'),
      good,
    );
    expect(UpdateService.parseSha256SumFile(sum, 'Other.apk'), isNull);
  });

  group('checksum manifest parsing', () {
    const apk = 'app-release.apk';
    const hash =
        '2df2495d32a965c227e0bd6e9d6caa165b25b6ff8064e789ecdc1cd2e0e58d8a';

    test('accepts the published 82-byte v1.2.0+13 manifest', () {
      final bytes = utf8.encode('$hash  app-release.apk\n');
      expect(bytes.length, 82);
      final manifest = UpdateService.parseSha256ManifestBytes(bytes);
      expect(manifest.hashFor(apk), hash);
      expect(manifest.malformedLines, 0);

      // The 1.1.8 updater (unchanged parser since 1.1.7) matches lines with
      // ^([a-fA-F0-9]{64})\s+\*?(.+)$ and splits the filename on '/'.
      final legacy = RegExp(r'^([a-fA-F0-9]{64})\s+\*?(.+)$');
      final match = legacy.firstMatch(utf8.decode(bytes).trim());
      expect(match?.group(1)?.toLowerCase(), hash);
      expect(match?.group(2)?.trim().split('/').last, apk);
    });

    test('strips a UTF-8 BOM and accepts CRLF', () {
      final bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode('$hash  $apk\r\n')];
      final manifest = UpdateService.parseSha256ManifestBytes(bytes);
      expect(manifest.hashFor(apk), hash);
    });

    test('decodes UTF-16 with BOM but still requires hash and name on one line', () {
      List<int> utf16Le(String text) {
        final bytes = <int>[0xFF, 0xFE];
        for (final unit in text.codeUnits) {
          bytes.add(unit & 0xFF);
          bytes.add((unit >> 8) & 0xFF);
        }
        return bytes;
      }

      final ok = UpdateService.parseSha256ManifestBytes(
        utf16Le('$hash  $apk\n'),
      );
      expect(ok.hashFor(apk), hash);

      // The broken 168-byte asset had the hash and filename on separate lines.
      final broken = UpdateService.parseSha256ManifestBytes(
        utf16Le('$hash\r\n$apk\r\n'),
      );
      expect(broken.hashFor(apk), isNull);
      expect(broken.entries, isEmpty);
      expect(broken.malformedLines, 2);
      expect(broken.describeMissing(apk), contains('malformed'));
    });

    test('rejects non-UTF-8 bytes and reports the problem', () {
      expect(
        () => UpdateService.parseSha256ManifestBytes([0xC3, 0x28]),
        throwsFormatException,
      );
      expect(
        UpdateService.parseSha256ManifestBytes(const []).describeMissing(apk),
        contains('empty'),
      );
    });

    test('describeMissing names the listed assets when the target is absent', () {
      final manifest = UpdateService.parseSha256ManifestBytes(
        utf8.encode('$hash  other.apk\n'),
      );
      final message = manifest.describeMissing(apk);
      expect(message, contains('does not list app-release.apk'));
      expect(message, contains('other.apk'));
    });
  });

  test('fromGitHubJson parses release metadata and assets', () {
    final parsed = UpdateRelease.fromGitHubJson({
      'tag_name': 'v1.1.7',
      'body': 'notes',
      'html_url': 'https://example.invalid/release',
      'prerelease': true,
      'assets': [
        {
          'name': 'Sonelix-Android-universal.apk',
          'browser_download_url': 'https://example.invalid/a.apk',
          'url': 'https://api.github.com/repos/x/y/releases/assets/1',
          'id': 1,
          'size': 12,
        },
      ],
    });
    expect(parsed, isNotNull);
    expect(parsed!.version, '1.1.7');
    expect(parsed.prerelease, isTrue);
    expect(parsed.apkAsset?.url, 'https://example.invalid/a.apk');
  });

  test('apkAsset prefers documented names and rejects ambiguous APKs', () {
    final preferred = UpdateRelease(
      tag: 'v1.1.7',
      version: '1.1.7',
      notes: '',
      htmlUrl: '',
      prerelease: false,
      assets: [
        asset('Sonelix-1.1.7-universal.apk'),
        asset('Sonelix-Android-universal.apk'),
      ],
    );
    expect(preferred.apkAsset?.name, 'Sonelix-Android-universal.apk');

    final ambiguous = UpdateRelease(
      tag: 'v1.1.7',
      version: '1.1.7',
      notes: '',
      htmlUrl: '',
      prerelease: false,
      assets: [asset('a.apk'), asset('b.apk')],
    );
    expect(ambiguous.apkAsset, isNull);
  });

  test('sumsAsset finds SHA256SUMS.txt', () {
    final found = UpdateRelease(
      tag: 'v1.1.7',
      version: '1.1.7',
      notes: '',
      htmlUrl: '',
      prerelease: false,
      assets: [asset('SHA256SUMS.txt')],
    );
    expect(found.sumsAsset?.name, 'SHA256SUMS.txt');
  });

  group('selectLatest', () {
    test('stable channel ignores pre-releases', () {
      final selected = UpdateService.selectLatest([
        release('1.1.6'),
        release('1.1.7', prerelease: true),
      ], includePrerelease: false);
      expect(selected?.version, '1.1.6');
    });

    test('pre-release channel includes pre-releases', () {
      final selected = UpdateService.selectLatest([
        release('1.1.6'),
        release('1.1.7', prerelease: true),
      ], includePrerelease: true);
      expect(selected?.version, '1.1.7');
    });

    test('picks the highest semantic version', () {
      final selected = UpdateService.selectLatest([
        release('1.1.6'),
        release('1.2.0', prerelease: true),
        release('1.1.7'),
      ], includePrerelease: true);
      expect(selected?.version, '1.2.0');
    });

    test('ignores releases that cannot be verified', () {
      final selected = UpdateService.selectLatest([
        release('1.1.7', withSums: false),
        release('1.1.6'),
      ], includePrerelease: true);
      expect(selected?.version, '1.1.6');
    });

    test('returns null when no release qualifies', () {
      expect(
        UpdateService.selectLatest([
          release('1.1.7', prerelease: true),
        ], includePrerelease: false),
        isNull,
      );
      expect(
        UpdateService.selectLatest([
          release('1.1.7', withApk: false),
        ], includePrerelease: true),
        isNull,
      );
      expect(
        UpdateService.selectLatest(const [], includePrerelease: true),
        isNull,
      );
    });

    test('a 1.3.0 release with split APKs and an AAB selects the universal APK', () {
      final manifest = UpdateService.parseSha256ManifestBytes(
        utf8.encode(
          '${'1' * 64}  Sonelix-Android-universal.apk\n'
          '${'2' * 64}  Sonelix-Android-arm64-v8a.apk\n'
          '${'3' * 64}  Sonelix-Android-x86_64.apk\n'
          '${'4' * 64}  Sonelix-Android.aab\n',
        ),
      );
      final candidate = UpdateRelease(
        tag: 'v1.3.0+14',
        version: '1.3.0+14',
        notes: '',
        htmlUrl: 'https://example.invalid/v1.3.0',
        prerelease: true,
        assets: [
          asset('Sonelix-Android-universal.apk'),
          asset('Sonelix-Android-arm64-v8a.apk'),
          asset('Sonelix-Android-x86_64.apk'),
          asset('Sonelix-Android.aab'),
          asset('SHA256SUMS.txt'),
        ],
      );
      final selected = UpdateService.selectLatest([
        candidate,
        release('1.2.0+13', prerelease: true),
      ], includePrerelease: true);
      expect(selected?.version, '1.3.0+14');
      expect(selected?.apkAsset?.name, 'Sonelix-Android-universal.apk');
      expect(
        manifest.hashFor(selected!.apkAsset!.name),
        '1' * 64,
      );
      expect(UpdateService.isNewer('1.3.0+14', '1.2.0+13'), isTrue);
    });
  });
}
