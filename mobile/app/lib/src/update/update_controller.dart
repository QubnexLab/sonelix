import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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

abstract class UpdateTokenStore {
  Future<String?> read();
  Future<void> write(String? value);
}

class SecureUpdateTokenStore implements UpdateTokenStore {
  final FlutterSecureStorage _storage;
  const SecureUpdateTokenStore([this._storage = const FlutterSecureStorage()]);

  @override
  Future<String?> read() async {
    try {
      return await _storage.read(key: kUpdateTokenKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String? value) async {
    if (value == null || value.trim().isEmpty) {
      await _storage.delete(key: kUpdateTokenKey);
      return;
    }
    await _storage.write(key: kUpdateTokenKey, value: value.trim());
  }
}

/// Owns update state, the 24-hour startup check, download progress and the
/// verified install hand-off. No token is ever written to logs or preferences.
class UpdateController extends ChangeNotifier {
  static final UpdateController instance = UpdateController();

  final ReleaseSource _source;
  final UpdatePlatform _platform;
  final ApkDownloader _downloader;
  final UpdateTokenStore _tokenStore;
  final Future<Directory> Function() _tempDirectory;
  final DateTime Function() _now;

  UpdateController({
    ReleaseSource? source,
    UpdatePlatform? platform,
    ApkDownloader? downloader,
    UpdateTokenStore? tokenStore,
    Future<Directory> Function()? tempDirectory,
    DateTime Function()? now,
  })  : _source = source ??
            UpdateService(
              owner: kUpdateOwner,
              repo: kUpdateRepo,
              currentVersion: kSonelixVersionName,
            ),
        _platform = platform ?? MethodChannelUpdatePlatform(),
        _downloader = downloader ?? HttpApkDownloader(),
        _tokenStore = tokenStore ?? const SecureUpdateTokenStore(),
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
  bool _hasToken = false;
  bool _initialized = false;
  DateTime? _lastCheck;
  DownloadCancelToken? _cancelToken;
  Future<void>? _initFuture;
  DateTime _lastProgressNotify = DateTime.fromMillisecondsSinceEpoch(0);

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
  bool get hasToken => _hasToken;
  bool get isAndroid => _platform.isAndroid;
  bool get isIOS => _platform.isIOS;
  bool get iosHandoffAvailable => kIosStoreUrl.isNotEmpty;
  String get iosStoreUrl => kIosStoreUrl;
  AppInfo? get appInfo => _appInfo;

  String get currentVersion => _appInfo?.versionName.isNotEmpty == true
      ? _appInfo!.versionName
      : kSonelixVersionName;
  int get currentVersionCode =>
      _appInfo?.versionCode ?? kSonelixVersionCode;
  String get packageId =>
      _appInfo?.packageId.isNotEmpty == true ? _appInfo!.packageId : kAndroidPackageId;
  String get displayVersion => '$currentVersion+$currentVersionCode';

  bool get updateAvailable =>
      _release != null && UpdateService.isNewer(_release!.version, currentVersion);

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
    try {
      final prefs = await SharedPreferences.getInstance();
      _autoCheck = prefs.getBool(kUpdateAutoCheckKey) ?? true;
      _wifiOnly = prefs.getBool(kUpdateWifiOnlyKey) ?? true;
      _includePrerelease = prefs.getBool(kUpdatePrereleaseKey) ?? false;
      final millis = prefs.getInt(kUpdateLastCheckKey);
      _lastCheck = millis == null ? null : DateTime.fromMillisecondsSinceEpoch(millis);
    } catch (_) {
      // Defaults remain usable if preferences are unavailable.
    }
    try {
      final token = await _tokenStore.read();
      _hasToken = token != null && token.trim().isNotEmpty;
    } catch (_) {
      _hasToken = false;
    }
    _initialized = true;
    notifyListeners();
  }

  Future<UpdateCheckResult?> maybeAutoCheck() async {
    await initialize();
    // iOS updates are delivered only through TestFlight or the App Store.
    if (!_platform.isAndroid) return null;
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
      final token = await _tokenStore.read();
      final result = await _source.fetchLatest(
        currentVersion: currentVersion,
        token: token,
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
    if (_wifiOnly) {
      final wifi = await _platform.isWifiConnected();
      if (!wifi) {
        _phase = UpdatePhase.error;
        _error = 'Wi-Fi is required for downloads. Connect to Wi-Fi or turn off Wi-Fi only in Settings.';
        notifyListeners();
        return;
      }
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

    final token = await _tokenStore.read();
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
        token: token,
        onProgress: (received, total) => _onProgress(received, total),
      );
      await _downloader.download(
        sums,
        destPath: sumsPath,
        cancelToken: _cancelToken!,
        token: token,
        onProgress: (_, _) {},
      );
      if (_cancelToken?.isCancelled == true) throw const UpdateCancelled();

      _phase = UpdatePhase.verifying;
      _message = 'Verifying checksum and signing identity...';
      notifyListeners();

      final expected = UpdateService.parseSha256SumFile(
        await File(sumsPath).readAsString(),
        apk.name,
      );
      if (expected == null) {
        throw const UpdateDownloadException(
          'SHA256SUMS.txt does not contain this APK.',
          retryable: false,
        );
      }
      final actual = await _fileSha256(apkPath);
      if (actual != expected) {
        throw const UpdateDownloadException(
          'Checksum mismatch. The download was rejected.',
          retryable: false,
        );
      }
      final verification = await _platform.verifyApk(
        path: apkPath,
        expectedPackageId: packageId,
        minVersionCode: currentVersionCode + 1,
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

      _phase = UpdatePhase.installing;
      _message = 'Opening the Android installer...';
      notifyListeners();
      final install = await _platform.installApk(apkPath);
      if (install.needsPermission) {
        _phase = UpdatePhase.available;
        _message = 'Allow Sonelix to install unknown apps, then tap Install again.';
        _error = null;
        notifyListeners();
        return;
      }
      if (!install.opened) {
        throw UpdateDownloadException(
          install.error?.isNotEmpty == true
              ? install.error!
              : 'Could not open the Android installer.',
          retryable: false,
        );
      }
      _phase = UpdatePhase.installing;
      _message = 'Installer opened. Confirm the update to keep your data.';
      _error = null;
      notifyListeners();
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

  Future<void> saveToken(String? value) async {
    await _tokenStore.write(value);
    final token = await _tokenStore.read();
    _hasToken = token != null && token.trim().isNotEmpty;
    notifyListeners();
  }

  /// Used only to pre-fill the obscured token dialog. Never log the result.
  Future<String?> readTokenForEditing() => _tokenStore.read();

  Future<void> _recordCheck() async {
    _lastCheck = _now();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(kUpdateLastCheckKey, _lastCheck!.millisecondsSinceEpoch);
    } catch (_) {}
  }

  void _onProgress(int received, int total) {
    _received = received;
    _total = total;
    _progress = total > 0 ? (received / total).clamp(0.0, 1.0) : 0;
    final now = _now();
    if (now.difference(_lastProgressNotify) >= const Duration(milliseconds: 120)) {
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
