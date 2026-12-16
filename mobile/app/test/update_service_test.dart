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
  });
}
