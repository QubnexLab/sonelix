import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'update_constants.dart';
import 'update_downloader.dart';
import 'update_platform.dart';
import 'update_service.dart';

enum UpdatePhase {
  idle,
  checking,
  available,
  downloading,
  verifying,
  installing,
  upToDate,
  error,
}

/// Owns update state, the 24-hour startup check, download progress and the
/// verified install hand-off. Public GitHub Releases require no token.
class UpdateController extends ChangeNotifier {
  static final UpdateController instance = UpdateController();

  final ReleaseSource _source;
  final UpdatePlatform _platform;
  final ApkDownloader _downloader;
  final Future<Directory> Function() _tempDirectory;
  final DateTime Function() _now;

  UpdateController({
    ReleaseSource? source,
    UpdatePlatform? platform,
    ApkDownloader? downloader,
    Future<Directory> Function()? tempDirectory,
    DateTime Function()? now,
  }) : _source =
           source ?? UpdateService(owner: kUpdateOwner, repo: kUpdateRepo),
       _platform = platform ?? MethodChannelUpdatePlatform(),
       _downloader = downloader ?? HttpApkDownloader(),
       _tempDirectory = tempDirectory ?? getTemporaryDirectory,
       _now = now ?? DateTime.now;

  UpdatePhase _phase = UpdatePhase.idle;
  UpdateRelease? _release;
  AppInfo? _appInfo;
  String? _message;
  String? _error;
  double _progress = 0;
  int _received = 0;
  int _total = 0;
  bool _autoCheck = true;
  bool _wifiOnly = true;
  bool _includePrerelease = false;
  bool _initialized = false;
  DateTime? _lastCheck;
  DownloadCancelToken? _cancelToken;
  Future<void>? _initFuture;
  DateTime _lastProgressNotify = DateTime.fromMillisecondsSinceEpoch(0);
  String? _verifiedApkPath;
  String? _verifiedApkVersion;
  String? _verifiedApkSha256;

  UpdatePhase get phase => _phase;
  UpdateRelease? get release => _release;
  String? get message => _message;
  String? get error => _error;
  double get progress => _progress;
  int get receivedBytes => _received;
  int get totalBytes => _total;
  bool get autoCheck => _autoCheck;
  bool get wifiOnly => _wifiOnly;
  bool get includePrerelease => _includePrerelease;
  bool get isAndroid => _platform.isAndroid;
  bool get isIOS => _platform.isIOS;
  bool get iosHandoffAvailable => kIosStoreUrl.isNotEmpty;
  String get iosStoreUrl => kIosStoreUrl;
  AppInfo? get appInfo => _appInfo;

  String get currentVersion => _appInfo?.versionName.isNotEmpty == true
      ? _appInfo!.versionName
      : kSonelixVersionName;
  int get currentVersionCode => _appInfo?.versionCode ?? kSonelixVersionCode;
  String get packageId => _appInfo?.packageId.isNotEmpty == true
      ? _appInfo!.packageId
      : kAndroidPackageId;
  String get displayVersion => '$currentVersion+$currentVersionCode';

  bool get updateAvailable =>
      _release != null &&
      UpdateService.isNewer(
        _release!.version,
        '$currentVersion+$currentVersionCode',
      );

  bool get hasVerifiedDownload =>
      _verifiedApkPath != null &&
      _verifiedApkVersion == _release?.version &&
      File(_verifiedApkPath!).existsSync();

  String? get verifiedApkPath => _verifiedApkPath;

  bool get busy =>
      _phase == UpdatePhase.checking ||
      _phase == UpdatePhase.downloading ||
      _phase == UpdatePhase.verifying ||
      _phase == UpdatePhase.installing;

  Future<void> initialize() => _initFuture ??= _initialize();

  Future<void> _initialize() async {
    try {
      _appInfo = await _platform.appInfo();
    } catch (_) {
      _appInfo = null;
    }
    await _loadPreferences();
    _initialized = true;
    notifyListeners();
  }

  /// Re-read updater preferences after a backup restore. The verified APK
  /// state is loaded from the restored preferences, which never contain
  /// temporary download paths or checksums.
  Future<void> reloadPreferences() async {
    await _loadPreferences();
    notifyListeners();
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _autoCheck = prefs.getBool(kUpdateAutoCheckKey) ?? true;
      _wifiOnly = prefs.getBool(kUpdateWifiOnlyKey) ?? true;
      _includePrerelease = prefs.getBool(kUpdatePrereleaseKey) ?? false;
      final millis = prefs.getInt(kUpdateLastCheckKey);
      _lastCheck = millis == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(millis);
      _verifiedApkPath = prefs.getString('update_verified_apk_path');
      _verifiedApkVersion = prefs.getString('update_verified_apk_version');
      _verifiedApkSha256 = prefs.getString('update_verified_apk_sha256');
    } catch (_) {
      // Defaults remain usable if preferences are unavailable.
    }
  }

  Future<UpdateCheckResult?> maybeAutoCheck() async {
    await initialize();
    // iOS updates are delivered only through TestFlight or the App Store.
    if (!_platform.isAndroid) return null;
    await syncInstalledVersion();
    if (!_autoCheck) return null;
    final last = _lastCheck;
    if (last != null && _now().difference(last) < kUpdateCheckInterval) {
      return null;
    }
    return checkForUpdates(manual: false);
  }

  Future<UpdateCheckResult?> checkForUpdates({bool manual = true}) async {
    await initialize();
    if (_phase == UpdatePhase.checking || _phase == UpdatePhase.downloading) {
      return null;
    }
    _phase = UpdatePhase.checking;
    _error = null;
    _message = manual ? 'Checking for updates...' : null;
    notifyListeners();
    try {
      final result = await _source.fetchLatest(
        currentVersion: '$currentVersion+$currentVersionCode',
        includePrerelease: _includePrerelease,
      );
      await _recordCheck();
      if (result.error != null) {
        _release = null;
        _phase = UpdatePhase.error;
        _error = result.error;
        _message = null;
        notifyListeners();
        return result;
      }
      _release = result.latest;
      if (result.updateAvailable) {
        _phase = UpdatePhase.available;
        _message = 'Update available: ${result.latest!.version}';
        _error = null;
      } else if (result.latest == null) {
        _phase = UpdatePhase.upToDate;
        _message = 'No release is available for this channel yet.';
        _error = null;
      } else {
        _phase = UpdatePhase.upToDate;
        _message = 'You are on the latest version ($currentVersion).';
        _error = null;
      }
      notifyListeners();
      return result;
    } catch (_) {
      _phase = UpdatePhase.error;
      _error = 'Update check failed. Try again later.';
      _message = null;
      notifyListeners();
      return null;
    }
  }

  Future<void> downloadAndInstall() async {
    await initialize();
    if (_phase == UpdatePhase.downloading ||
        _phase == UpdatePhase.verifying ||
        _phase == UpdatePhase.installing) {
      return;
    }
    if (_release == null || !updateAvailable) {
      final result = await checkForUpdates();
      if (result == null || !result.updateAvailable) return;
    }
    if (!_platform.isAndroid) {
      _phase = UpdatePhase.available;
      _message = 'iOS updates are delivered through TestFlight or the App Store.';
      _error = null;
      notifyListeners();
      return;
    }

    final release = _release;
    if (release == null) return;
    final apk = release.apkAsset;
    final sums = release.sumsAsset;
    if (apk == null) {
      _phase = UpdatePhase.error;
      _error = 'This release does not contain a single verified APK asset.';
      notifyListeners();
      return;
    }
    if (sums == null) {
      _phase = UpdatePhase.error;
      _error = 'This release is missing SHA256SUMS.txt, so the download cannot be verified.';
      notifyListeners();
      return;
    }

    // Reuse a previously verified APK for this same release (no re-download).
    if (hasVerifiedDownload) {
      await installVerifiedDownload();
      return;
    }

    if (_wifiOnly) {
      final wifi = await _platform.isWifiConnected();
      if (!wifi) {
        _phase = UpdatePhase.error;
        _error = 'Wi-Fi is required for downloads. Connect to Wi-Fi or turn off Wi-Fi only in Settings.';
        notifyListeners();
        return;
      }
    }

    final temp = await _tempDirectory();
    final dir = Directory('${temp.path}${Platform.pathSeparator}updates');
    await dir.create(recursive: true);
    final safeVersion = release.version.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    final apkPath = '${dir.path}${Platform.pathSeparator}Sonelix-$safeVersion.apk';
    final sumsPath = '${dir.path}${Platform.pathSeparator}SHA256SUMS.txt';
    await _deleteQuietly(File(apkPath));
    await _deleteQuietly(File(sumsPath));

    _phase = UpdatePhase.downloading;
    _message = 'Downloading Sonelix ${release.version}...';
    _error = null;
    _progress = 0;
    _received = 0;
    _total = apk.size;
    _cancelToken = DownloadCancelToken();
    notifyListeners();
    try {
      await _downloader.download(
        apk,
        destPath: apkPath,
        cancelToken: _cancelToken!,
        onProgress: (received, total) => _onProgress(received, total),
      );
      await _downloader.download(
        sums,
        destPath: sumsPath,
        cancelToken: _cancelToken!,
        onProgress: (_, _) {},
      );
      if (_cancelToken?.isCancelled == true) throw const UpdateCancelled();

      _phase = UpdatePhase.verifying;
      _message = 'Verifying SHA-256, package, version and signing certificate...';
      notifyListeners();

      final Sha256Manifest manifest;
      try {
        manifest = UpdateService.parseSha256ManifestBytes(
          await File(sumsPath).readAsBytes(),
        );
      } on FormatException catch (e) {
        throw UpdateDownloadException(e.message, retryable: false);
      }
      final expected = manifest.hashFor(apk.name);
      if (expected == null) {
        throw UpdateDownloadException(
          manifest.describeMissing(apk.name),
          retryable: false,
        );
      }
      await _verifyDownload(apkPath, release.version, expected);
      await _saveVerifiedDownload(apkPath, release.version, expected);
      await _openInstaller(apkPath);
    } on UpdateCancelled {
      _phase = UpdatePhase.available;
      _message = 'Download cancelled.';
      _error = null;
      _progress = 0;
      await _deleteQuietly(File(apkPath));
      await _deleteQuietly(File(sumsPath));
      notifyListeners();
    } on UpdateDownloadException catch (e) {
      _phase = UpdatePhase.error;
      _error = e.message;
      _message = null;
      notifyListeners();
    } catch (_) {
      _phase = UpdatePhase.error;
      _error = 'Update failed. Check your connection and try again.';
      _message = null;
      notifyListeners();
    } finally {
      _cancelToken = null;
    }
  }

  Future<void> _verifyDownload(String path, String version, String? expected) async {
    if (expected == null || await _fileSha256(path) != expected) {
      throw const UpdateDownloadException(
        'Checksum mismatch. The download was rejected.',
        retryable: false,
      );
    }
    final verification = await _platform.verifyApk(
      path: path,
      expectedPackageId: packageId,
      minVersionCode: UpdateService.requiredVersionCode(version, currentVersionCode),
      expectedSignerSha256: _appInfo?.signerSha256 ?? '',
    );
    if (!verification.valid) {
      throw UpdateDownloadException(
        verification.error?.isNotEmpty == true
            ? verification.error!
            : 'APK verification failed. The download was rejected.',
        retryable: false,
      );
    }
  }

  Future<void> installVerifiedDownload() async {
    await initialize();
    final release = _release;
    if (release == null || !hasVerifiedDownload) {
      _phase = UpdatePhase.error;
      _error = 'No verified update is ready to install. Download it first.';
      _message = null;
      notifyListeners();
      return;
    }
    final apkPath = _verifiedApkPath!;
    try {
      await _verifyDownload(apkPath, release.version, _verifiedApkSha256);
    } catch (e) {
      _verifiedApkPath = null;
      _verifiedApkVersion = null;
      _verifiedApkSha256 = null;
      await _clearVerifiedDownloadPrefs();
      _phase = UpdatePhase.error;
      _error = e is UpdateDownloadException
          ? e.message
          : 'APK verification failed. The download was rejected.';
      _message = null;
      notifyListeners();
      return;
    }
    await _openInstaller(apkPath);
  }

  Future<void> _openInstaller(String apkPath) async {
    _phase = UpdatePhase.installing;
    _message = 'Opening the Android installer...';
    _error = null;
    notifyListeners();
    final install = await _platform.installApk(apkPath);
    if (install.needsPermission) {
      _phase = UpdatePhase.available;
      _message = 'Allow Sonelix to install updates, then tap "Install downloaded update". The downloaded APK is verified and ready.';
      _error = null;
      notifyListeners();
      return;
    }
    if (!install.opened) {
      _phase = UpdatePhase.error;
      _error = install.error?.isNotEmpty == true
          ? install.error!
          : 'Could not open the Android installer.';
      _message = null;
      notifyListeners();
      return;
    }
    _phase = UpdatePhase.installing;
    _message = 'Installer opened. Confirm the update in Android. Your data stays on device.';
    _error = null;
    notifyListeners();
  }

  /// Re-read installed app version after returning from installer/settings.
  Future<void> syncInstalledVersion() async {
    await initialize();
    if (!_platform.isAndroid) return;
    try {
      final info = await _platform.appInfo();
      final oldCode = _appInfo?.versionCode ?? kSonelixVersionCode;
      _appInfo = info;
      if (info.versionCode > oldCode) {
        _verifiedApkPath = null;
        _verifiedApkVersion = null;
        await _clearVerifiedDownloadPrefs();
        _phase = UpdatePhase.upToDate;
        _message = 'Update installed successfully (version ${info.versionName}+${info.versionCode}).';
        _error = null;
        _release = null;
        notifyListeners();
      } else if (_verifiedApkPath != null && hasVerifiedDownload && _release != null && updateAvailable) {
        // Keep ready-to-install state visible.
        if (_phase != UpdatePhase.downloading && _phase != UpdatePhase.verifying) {
          _phase = UpdatePhase.available;
          _message = _message ?? 'Verified update is ready to install.';
          notifyListeners();
        }
      }
    } catch (_) {}
  }

  void cancelDownload() {
    _cancelToken?.cancel();
    _message = 'Cancelling download...';
    notifyListeners();
  }

  Future<void> retryDownload() async {
    if (_phase == UpdatePhase.error) {
      _error = null;
      _message = null;
      notifyListeners();
    }
    await downloadAndInstall();
  }

  Future<void> setAutoCheck(bool value) async {
    _autoCheck = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kUpdateAutoCheckKey, value);
    } catch (_) {}
  }

  Future<void> setWifiOnly(bool value) async {
    _wifiOnly = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kUpdateWifiOnlyKey, value);
    } catch (_) {}
  }

  Future<void> setIncludePrerelease(bool value) async {
    if (_includePrerelease == value) return;
    _includePrerelease = value;
    _release = null;
    _phase = UpdatePhase.idle;
    _message = null;
    _error = null;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kUpdatePrereleaseKey, value);
    } catch (_) {}
  }

  Future<void> _recordCheck() async {
    _lastCheck = _now();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        kUpdateLastCheckKey,
        _lastCheck!.millisecondsSinceEpoch,
      );
    } catch (_) {}
  }

  Future<void> _saveVerifiedDownload(String path, String version, String sha256) async {
    _verifiedApkPath = path;
    _verifiedApkVersion = version;
    _verifiedApkSha256 = sha256;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('update_verified_apk_path', path);
      await prefs.setString('update_verified_apk_version', version);
      await prefs.setString('update_verified_apk_sha256', sha256);
    } catch (_) {}
  }

  Future<void> _clearVerifiedDownloadPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('update_verified_apk_path');
      await prefs.remove('update_verified_apk_version');
      await prefs.remove('update_verified_apk_sha256');
    } catch (_) {}
  }

  void _onProgress(int received, int total) {
    _received = received;
    _total = total;
    _progress = total > 0 ? (received / total).clamp(0.0, 1.0) : 0;
    final now = _now();
    if (now.difference(_lastProgressNotify) >=
        const Duration(milliseconds: 120)) {
      _lastProgressNotify = now;
      notifyListeners();
    }
  }

  Future<String> _fileSha256(String path) async {
    final digest = await sha256.bind(File(path).openRead()).first;
    return digest.toString();
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  bool get initialized => _initialized;
}
