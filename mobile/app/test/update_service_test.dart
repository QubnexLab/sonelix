import 'package:flutter_test/flutter_test.dart';
import 'package:ytm_mobile/src/update/update_service.dart';

UpdateAsset asset(String name, {int size = 10}) => UpdateAsset(
      name: name,
      url: 'https://github.com/example/$name',
      apiUrl: 'https://api.github.com/repos/example/assets/1',
      id: 1,
      size: size,
    );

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
    final release = UpdateRelease.fromGitHubJson({
      'tag_name': 'v1.1.6',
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
    expect(release, isNotNull);
    expect(release!.version, '1.1.6');
    expect(release.prerelease, isTrue);
    expect(release.apkAsset?.url, 'https://example.invalid/a.apk');
  });

  test('apkAsset prefers documented names and rejects ambiguous APKs', () {
    final preferred = UpdateRelease(
      tag: 'v1.1.6',
      version: '1.1.6',
      notes: '',
      htmlUrl: '',
      prerelease: false,
      assets: [
        asset('Sonelix-1.1.6-universal.apk'),
        asset('Sonelix-Android-universal.apk'),
      ],
    );
    expect(preferred.apkAsset?.name, 'Sonelix-Android-universal.apk');

    final ambiguous = UpdateRelease(
      tag: 'v1.1.6',
      version: '1.1.6',
      notes: '',
      htmlUrl: '',
      prerelease: false,
      assets: [asset('a.apk'), asset('b.apk')],
    );
    expect(ambiguous.apkAsset, isNull);
  });

  test('sumsAsset finds SHA256SUMS.txt', () {
    final release = UpdateRelease(
      tag: 'v1.1.6',
      version: '1.1.6',
      notes: '',
      htmlUrl: '',
      prerelease: false,
      assets: [asset('SHA256SUMS.txt')],
    );
    expect(release.sumsAsset?.name, 'SHA256SUMS.txt');
  });
}
