import 'dart:io';

import 'package:flutter/services.dart';

import 'update_constants.dart';

class AppInfo {
  final String packageId;
  final String versionName;
  final int versionCode;
  final String signerSha256;

  const AppInfo({
    required this.packageId,
    required this.versionName,
    required this.versionCode,
    required this.signerSha256,
  });

  factory AppInfo.fromMap(Map<dynamic, dynamic> map) {
    return AppInfo(
      packageId: (map['packageId'] as String? ?? '').trim(),
      versionName: (map['versionName'] as String? ?? '').trim(),
      versionCode: (map['versionCode'] as num?)?.toInt() ?? 0,
      signerSha256: (map['signerSha256'] as String? ?? '').trim().toLowerCase(),
    );
  }
}

class ApkVerification {
  final bool valid;
  final String packageId;
  final int versionCode;
  final String signerSha256;
  final String? error;

  const ApkVerification({
    required this.valid,
    required this.packageId,
    required this.versionCode,
    required this.signerSha256,
    this.error,
  });

  factory ApkVerification.fromMap(Map<dynamic, dynamic> map) {
    return ApkVerification(
      valid: map['valid'] == true,
      packageId: (map['packageId'] as String? ?? '').trim(),
      versionCode: (map['versionCode'] as num?)?.toInt() ?? 0,
      signerSha256: (map['signerSha256'] as String? ?? '').trim().toLowerCase(),
      error: (map['error'] as String?)?.trim(),
    );
  }
}

class InstallResult {
  final bool opened;
  final bool needsPermission;
  final String? error;

  const InstallResult({
    required this.opened,
    required this.needsPermission,
    this.error,
  });

  factory InstallResult.fromMap(Map<dynamic, dynamic> map) {
    return InstallResult(
      opened: map['opened'] == true,
      needsPermission: map['needsPermission'] == true,
      error: (map['error'] as String?)?.trim(),
    );
  }
}

abstract class UpdatePlatform {
  bool get isAndroid;
  bool get isIOS;
  Future<AppInfo> appInfo();
  Future<bool> isWifiConnected();
  Future<bool> canInstallPackages();
  Future<void> openInstallPermissionSettings();
  Future<ApkVerification> verifyApk({
    required String path,
    required String expectedPackageId,
    required int minVersionCode,
    required String expectedSignerSha256,
  });
  Future<InstallResult> installApk(String path);
}

/// Thin bridge to the native Android updater channel.
///
/// APK parsing, signature comparison and the installer intent all stay on the
/// Android side so a malicious archive is rejected before any install prompt.
class MethodChannelUpdatePlatform implements UpdatePlatform {
  static const MethodChannel _channel = MethodChannel('dev.ytmrs/updater');

  @override
  bool get isAndroid => Platform.isAndroid;

  @override
  bool get isIOS => Platform.isIOS;

  @override
  Future<AppInfo> appInfo() async {
    if (!isAndroid) {
      return const AppInfo(
        packageId: kIosPackageId,
        versionName: kSonelixVersionName,
        versionCode: kSonelixVersionCode,
        signerSha256: '',
      );
    }
    final map = await _channel.invokeMapMethod<String, dynamic>('appInfo');
    if (map == null) throw StateError('Android app info unavailable');
    return AppInfo.fromMap(map);
  }

  @override
  Future<bool> isWifiConnected() async {
    if (!isAndroid) return true;
    return await _channel.invokeMethod<bool>('isWifiConnected') ?? false;
  }

  @override
  Future<bool> canInstallPackages() async {
    if (!isAndroid) return false;
    return await _channel.invokeMethod<bool>('canInstallPackages') ?? true;
  }

  @override
  Future<void> openInstallPermissionSettings() async {
    if (!isAndroid) return;
    await _channel.invokeMethod<void>('openInstallPermissionSettings');
  }

  @override
  Future<ApkVerification> verifyApk({
    required String path,
    required String expectedPackageId,
    required int minVersionCode,
    required String expectedSignerSha256,
  }) async {
    if (!isAndroid) {
      return const ApkVerification(
        valid: false,
        packageId: '',
        versionCode: 0,
        signerSha256: '',
        error: 'APK verification is Android-only.',
      );
    }
    final map = await _channel.invokeMapMethod<String, dynamic>('verifyApk', {
      'path': path,
      'expectedPackageId': expectedPackageId,
      'minVersionCode': minVersionCode,
      'expectedSignerSha256': expectedSignerSha256,
    });
    if (map == null) {
      return const ApkVerification(
        valid: false,
        packageId: '',
        versionCode: 0,
        signerSha256: '',
        error: 'APK verification failed.',
      );
    }
    return ApkVerification.fromMap(map);
  }

  @override
  Future<InstallResult> installApk(String path) async {
    if (!isAndroid) {
      return const InstallResult(
        opened: false,
        needsPermission: false,
        error: 'Installation is Android-only. iOS updates use TestFlight or the App Store.',
      );
    }
    final map = await _channel.invokeMapMethod<String, dynamic>('installApk', {
      'path': path,
    });
    if (map == null) {
      return const InstallResult(
        opened: false,
        needsPermission: false,
        error: 'Could not open the Android installer.',
      );
    }
    return InstallResult.fromMap(map);
  }
}
