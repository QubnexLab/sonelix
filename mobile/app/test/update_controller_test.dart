import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ytm_mobile/src/update/update_constants.dart';
import 'package:ytm_mobile/src/update/update_controller.dart';
import 'package:ytm_mobile/src/update/update_downloader.dart';
import 'package:ytm_mobile/src/update/update_platform.dart';
import 'package:ytm_mobile/src/update/update_service.dart';

class FakeSource implements ReleaseSource {
  FakeSource(this.result);
  UpdateCheckResult result;
  int calls = 0;
  bool? lastIncludePrerelease;
  String? lastCurrentVersion;

  @override
  Future<UpdateCheckResult> fetchLatest({
    required String currentVersion,
    bool includePrerelease = false,
  }) async {
    calls++;
    lastIncludePrerelease = includePrerelease;
    lastCurrentVersion = currentVersion;
    return result;
  }
}

class FakePlatform implements UpdatePlatform {
  bool wifi = true;
  bool verifyValid = true;
  String? verifyError;
  bool installOpened = true;
  bool installNeedsPermission = false;
  bool canInstall = true;
  int installCalls = 0;
  String? installedPath;
  int? lastMinVersionCode;
  String? lastExpectedPackage;
  String? lastExpectedSigner;

  AppInfo info = const AppInfo(
    packageId: kAndroidPackageId,
    versionName: '1.1.6',
    versionCode: 10,
    signerSha256:
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  );

  @override
  bool get isAndroid => true;

  @override
  bool get isIOS => false;

  @override
  Future<AppInfo> appInfo() async => info;

  @override
  Future<bool> isWifiConnected() async => wifi;

  @override
  Future<bool> canInstallPackages() async => canInstall;

  @override
  Future<void> openInstallPermissionSettings() async {}

  @override
  Future<ApkVerification> verifyApk({
    required String path,
    required String expectedPackageId,
    required int minVersionCode,
    required String expectedSignerSha256,
  }) async {
    lastMinVersionCode = minVersionCode;
    lastExpectedPackage = expectedPackageId;
    lastExpectedSigner = expectedSignerSha256;
    return ApkVerification(
      valid: verifyValid,
      packageId: expectedPackageId,
      versionCode: minVersionCode,
      signerSha256: expectedSignerSha256,
      error: verifyError,
    );
  }

  @override
  Future<InstallResult> installApk(String path) async {
    // Count only the hand-off that actually reaches Android's installer.
    if (installNeedsPermission || !installOpened) {
      return InstallResult(
        opened: installOpened,
        needsPermission: installNeedsPermission,
        error: null,
      );
    }
    installCalls++;
    installedPath = path;
    return InstallResult(
      opened: true,
      needsPermission: false,
      error: null,
    );
  }
}

class FakeDownloader implements ApkDownloader {
  int calls = 0;
  List<int> apkBytes = const [];
  String? sumsContent;
  List<int>? sumsBytes;

  @override
  Future<String> download(
    UpdateAsset asset, {
    required String destPath,
    required DownloadCancelToken cancelToken,
    required void Function(int received, int total) onProgress,
  }) async {
    calls++;
    if (cancelToken.isCancelled) throw const UpdateCancelled();
    final bytes = asset.isApk
        ? apkBytes
        : (sumsBytes ?? utf8.encode(sumsContent ?? ''));
    final file = File(destPath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes);
    onProgress(bytes.length, bytes.length);
    return destPath;
  }
}

UpdateRelease buildRelease({String version = '1.1.7'}) {
  return UpdateRelease(
    tag: 'v$version',
    version: version,
    notes: 'Test release notes',
    htmlUrl: 'https://example.invalid/v$version',
    prerelease: true,
    assets: const [],
  );
}

UpdateRelease releaseWithAssets({String version = '1.1.7'}) {
  return UpdateRelease(
    tag: 'v$version',
    version: version,
    notes: 'Test release notes',
    htmlUrl: 'https://example.invalid/v$version',
    prerelease: true,
    assets: [
      UpdateAsset(
        name: 'Sonelix-Android-universal.apk',
        url: 'https://github.com/example/Sonelix-Android-universal.apk',
        apiUrl: 'https://api.github.com/repos/example/assets/1',
        id: 1,
        size: 16,
      ),
      UpdateAsset(
        name: 'SHA256SUMS.txt',
        url: 'https://github.com/example/SHA256SUMS.txt',
        apiUrl: 'https://api.github.com/repos/example/assets/2',
        id: 2,
        size: 120,
      ),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime.utc(2026, 12, 15, 12);
  late Directory temp;
  late FakeSource source;
  late FakePlatform platform;
  late FakeDownloader downloader;
  late UpdateController controller;

  UpdateController buildController() => UpdateController(
    source: source,
    platform: platform,
    downloader: downloader,
    tempDirectory: () async => temp,
    now: () => now,
  );

  setUp(() {
    temp = Directory.systemTemp.createTempSync('sonelix-update-test-');
    source = FakeSource(const UpdateCheckResult(updateAvailable: false));
    platform = FakePlatform();
    downloader = FakeDownloader();
    SharedPreferences.setMockInitialValues({
      kUpdateAutoCheckKey: true,
      kUpdateWifiOnlyKey: true,
      kUpdatePrereleaseKey: false,
    });
    controller = buildController();
  });

  tearDown(() {
    try {
      temp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('manual check reports an available newer release', () async {
    source.result = UpdateCheckResult(
      latest: releaseWithAssets(),
      updateAvailable: true,
    );
    await controller.initialize();
    await controller.checkForUpdates();
    expect(source.calls, 1);
    expect(source.lastCurrentVersion, '1.1.6+10');
    expect(controller.phase, UpdatePhase.available);
    expect(controller.updateAvailable, isTrue);
    expect(controller.release?.version, '1.1.7');
  });

  test('build-only update is available when the version name is unchanged', () async {
    source.result = UpdateCheckResult(
      latest: releaseWithAssets(version: '1.1.6+11'),
      updateAvailable: true,
    );
    await controller.initialize();
    await controller.checkForUpdates();
    expect(controller.updateAvailable, isTrue);
    expect(controller.release?.version, '1.1.6+11');
  });

  test('pre-release channel is passed to the release source', () async {
    source.result = const UpdateCheckResult(updateAvailable: false);
    await controller.initialize();
    await controller.setIncludePrerelease(true);
    await controller.checkForUpdates();
    expect(source.lastIncludePrerelease, isTrue);
  });

  test('Wi-Fi-only preference blocks download on mobile data', () async {
    platform.wifi = false;
    source.result = UpdateCheckResult(
      latest: releaseWithAssets(),
      updateAvailable: true,
    );
    await controller.initialize();
    await controller.downloadAndInstall();
    expect(controller.phase, UpdatePhase.error);
    expect(controller.error, contains('Wi-Fi'));
    expect(downloader.calls, 0);
    expect(platform.installedPath, isNull);
  });

  test('checksum mismatch is rejected before verification/install', () async {
    final bytes = utf8.encode('fake-apk-content');
    downloader.apkBytes = bytes;
    downloader.sumsContent = '${'0' * 64}  Sonelix-Android-universal.apk\n';
    source.result = UpdateCheckResult(
      latest: releaseWithAssets(),
      updateAvailable: true,
    );
    await controller.initialize();
    await controller.downloadAndInstall();
    expect(controller.phase, UpdatePhase.error);
    expect(controller.error, contains('Checksum mismatch'));
    expect(platform.installedPath, isNull);
  });

  test('malformed checksum manifest is rejected with a clear message', () async {
    final bytes = utf8.encode('fake-apk-content');
    downloader.apkBytes = bytes;
    downloader.sumsContent =
        '${'a' * 64}\nSonelix-Android-universal.apk\n';
    source.result = UpdateCheckResult(
      latest: releaseWithAssets(),
      updateAvailable: true,
    );
    await controller.initialize();
    await controller.downloadAndInstall();
    expect(controller.phase, UpdatePhase.error);
    expect(controller.error, contains('malformed'));
    expect(platform.installedPath, isNull);
  });

  test('checksum manifest that omits the APK names what it lists', () async {
    final bytes = utf8.encode('fake-apk-content');
    downloader.apkBytes = bytes;
    downloader.sumsContent = '${'a' * 64}  other.apk\n';
    source.result = UpdateCheckResult(
      latest: releaseWithAssets(),
      updateAvailable: true,
    );
    await controller.initialize();
    await controller.downloadAndInstall();
    expect(controller.phase, UpdatePhase.error);
    expect(controller.error, contains('does not list Sonelix-Android-universal.apk'));
    expect(controller.error, contains('other.apk'));
    expect(platform.installedPath, isNull);
  });

  test('non-UTF-8 checksum file is rejected before verification', () async {
    final bytes = utf8.encode('fake-apk-content');
    downloader.apkBytes = bytes;
    downloader.sumsBytes = const [0xC3, 0x28];
    source.result = UpdateCheckResult(
      latest: releaseWithAssets(),
      updateAvailable: true,
    );
    await controller.initialize();
    await controller.downloadAndInstall();
    expect(controller.phase, UpdatePhase.error);
    expect(controller.error, contains('not valid UTF-8'));
    expect(platform.installedPath, isNull);
  });

  test('valid checksum and verified APK open the installer', () async {
    final bytes = utf8.encode('fake-apk-content');
    final digest = sha256.convert(bytes).toString();
    downloader.apkBytes = bytes;
    downloader.sumsContent = '$digest  Sonelix-Android-universal.apk\n';
    source.result = UpdateCheckResult(
      latest: releaseWithAssets(),
      updateAvailable: true,
    );
    await controller.initialize();
    await controller.downloadAndInstall();
    expect(controller.phase, UpdatePhase.installing);
    expect(controller.error, isNull);
    expect(controller.message, contains('Installer opened'));
    expect(platform.installedPath, isNotNull);
    expect(platform.lastMinVersionCode, 11);
    expect(platform.lastExpectedPackage, kAndroidPackageId);
    expect(platform.lastExpectedSigner, platform.info.signerSha256);
    expect(downloader.calls, 2);
  });

  test('release build number raises the minimum version code', () async {
    final bytes = utf8.encode('fake-apk-content');
    final digest = sha256.convert(bytes).toString();
    downloader.apkBytes = bytes;
    downloader.sumsContent = '$digest  Sonelix-Android-universal.apk\n';
    source.result = UpdateCheckResult(
      latest: releaseWithAssets(version: '1.1.7+12'),
      updateAvailable: true,
    );
    await controller.initialize();
    await controller.downloadAndInstall();
    expect(platform.lastMinVersionCode, 12);
  });

  test('failed native verification never opens the installer', () async {
    final bytes = utf8.encode('fake-apk-content');
    final digest = sha256.convert(bytes).toString();
    downloader.apkBytes = bytes;
    downloader.sumsContent = '$digest  Sonelix-Android-universal.apk\n';
    platform.verifyValid = false;
    platform.verifyError =
        'APK signing certificate does not match the installed Sonelix signer.';
    source.result = UpdateCheckResult(
      latest: releaseWithAssets(),
      updateAvailable: true,
    );
    await controller.initialize();
    await controller.downloadAndInstall();
    expect(controller.phase, UpdatePhase.error);
    expect(controller.error, contains('signing certificate'));
    expect(platform.installedPath, isNull);
  });

  test('startup check is throttled to once every 24 hours', () async {
    SharedPreferences.setMockInitialValues({
      kUpdateAutoCheckKey: true,
      kUpdateLastCheckKey: now.millisecondsSinceEpoch,
    });
    controller = buildController();
    await controller.maybeAutoCheck();
    expect(source.calls, 0);
  });

  test('disabled auto-check never contacts the release source', () async {
    SharedPreferences.setMockInitialValues({kUpdateAutoCheckKey: false});
    controller = buildController();
    await controller.maybeAutoCheck();
    expect(source.calls, 0);
  });

  test('unsafe release tag cannot escape the update directory', () async {
    final bytes = utf8.encode('fake-apk-content');
    final digest = sha256.convert(bytes).toString();
    downloader.apkBytes = bytes;
    downloader.sumsContent = '$digest  Sonelix-Android-universal.apk\n';
    source.result = UpdateCheckResult(
      latest: releaseWithAssets(version: '1.1.7/../../escape'),
      updateAvailable: true,
    );
    await controller.initialize();
    await controller.downloadAndInstall();
    expect(controller.phase, UpdatePhase.installing);
    final path = platform.installedPath!;
    expect(path.contains('..${Platform.pathSeparator}'), isFalse);
    expect(path, contains('Sonelix-1.1.7_.._.._escape.apk'));
  });

  test('verified download is reused without re-downloading', () async {
    final bytes = utf8.encode('apk-bytes');
    final digest = sha256.convert(bytes).toString();
    downloader.apkBytes = bytes;
    downloader.sumsContent = '$digest  Sonelix-Android-universal.apk\n';
    source.result = UpdateCheckResult(latest: releaseWithAssets(version: '1.1.7'), updateAvailable: true);
    await controller.initialize();
    await controller.checkForUpdates();
    platform.installNeedsPermission = true;
    await controller.downloadAndInstall();
    expect(downloader.calls, 2); // apk + sums
    expect(platform.installCalls, 0); // permission is requested first
    expect(controller.hasVerifiedDownload, isTrue);
    expect(controller.phase, UpdatePhase.available);

    platform.installNeedsPermission = false;
    platform.installedPath = null;
    await controller.downloadAndInstall();
    expect(downloader.calls, 2); // reused, no re-download
    expect(platform.installCalls, 1); // one installer hand-off, not a duplicate
    expect(controller.phase, UpdatePhase.installing);
    expect(controller.message, contains('Installer opened'));
  });

  for (final changedFile in [true, false]) {
    test('install retry rejects a changed ${changedFile ? "APK" : "signer"}', () async {
      downloader.apkBytes = utf8.encode('original');
      downloader.sumsContent =
          '${sha256.convert(downloader.apkBytes)}  Sonelix-Android-universal.apk\n';
      platform.installNeedsPermission = true;
      source.result = UpdateCheckResult(latest: releaseWithAssets(version: '1.1.7'), updateAvailable: true);
      await controller.initialize();
      await controller.checkForUpdates();
      await controller.downloadAndInstall();
      platform.installedPath = null;
      platform.installNeedsPermission = false;
      if (changedFile) {
        await File(controller.verifiedApkPath!).writeAsString('changed');
      } else {
        platform.verifyValid = false;
        platform.verifyError = 'Signer mismatch';
      }
      await controller.installVerifiedDownload();
      expect(platform.installedPath, isNull);
      expect(controller.phase, UpdatePhase.error);
      expect(controller.hasVerifiedDownload, isFalse);
    });
  }

  test('permission-needed install keeps verified download ready', () async {
    final bytes = utf8.encode('apk-bytes');
    final digest = sha256.convert(bytes).toString();
    downloader.apkBytes = bytes;
    downloader.sumsContent = '$digest  Sonelix-Android-universal.apk\n';
    platform.installNeedsPermission = true;
    source.result = UpdateCheckResult(latest: releaseWithAssets(version: '1.1.7'), updateAvailable: true);
    await controller.initialize();
    await controller.checkForUpdates();
    await controller.downloadAndInstall();

    expect(controller.hasVerifiedDownload, isTrue);
    expect(controller.phase, UpdatePhase.available);
    expect(controller.message, contains('Install downloaded update'));

    platform.installNeedsPermission = false;
    await controller.installVerifiedDownload();
    expect(platform.installedPath, isNotNull);
    expect(downloader.calls, 2);
  });

  test('syncInstalledVersion marks update successful after install', () async {
    final bytes = utf8.encode('apk-bytes');
    final digest = sha256.convert(bytes).toString();
    downloader.apkBytes = bytes;
    downloader.sumsContent = '$digest  Sonelix-Android-universal.apk\n';
    source.result = UpdateCheckResult(latest: releaseWithAssets(version: '1.1.7'), updateAvailable: true);
    await controller.initialize();
    await controller.checkForUpdates();
    await controller.downloadAndInstall();
    expect(controller.hasVerifiedDownload, isTrue);

    platform.info = const AppInfo(
      packageId: kAndroidPackageId,
      versionName: '1.1.7',
      versionCode: 11,
      signerSha256: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    );
    await controller.syncInstalledVersion();

    expect(controller.phase, UpdatePhase.upToDate);
    expect(controller.message, contains('Update installed successfully'));
    expect(controller.hasVerifiedDownload, isFalse);
  });
}
