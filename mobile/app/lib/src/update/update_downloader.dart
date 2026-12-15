import 'dart:async';
import 'dart:io';

import 'update_service.dart';

class UpdateCancelled implements Exception {
  const UpdateCancelled();
}

class UpdateDownloadException implements Exception {
  final String message;
  final bool retryable;
  const UpdateDownloadException(this.message, {this.retryable = true});
  @override
  String toString() => message;
}

class DownloadCancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

abstract class ApkDownloader {
  Future<String> download(
    UpdateAsset asset, {
    required String destPath,
    required DownloadCancelToken cancelToken,
    String? token,
    required void Function(int received, int total) onProgress,
  });
}

/// Streams a release asset to disk with bounded retries and cancellation.
///
/// A token is attached only when the request host is a GitHub API host. Redirect
/// targets (GitHub's signed asset storage) are followed without the token so
/// credentials never leak to an unrelated origin.
class HttpApkDownloader implements ApkDownloader {
  final HttpClient _client;
  final int maxAttempts;

  HttpApkDownloader({HttpClient? client, this.maxAttempts = 3})
      : _client = client ??
            (HttpClient()
              ..connectionTimeout = const Duration(seconds: 15)
              ..idleTimeout = const Duration(seconds: 15));

  @override
  Future<String> download(
    UpdateAsset asset, {
    required String destPath,
    required DownloadCancelToken cancelToken,
    String? token,
    required void Function(int received, int total) onProgress,
  }) async {
    final file = File(destPath);
    await file.parent.create(recursive: true);
    Object? lastError;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      if (cancelToken.isCancelled) throw const UpdateCancelled();
      try {
        await _downloadOnce(
          asset,
          file,
          cancelToken,
          token,
          onProgress,
        );
        return destPath;
      } on UpdateCancelled {
        await _deleteQuietly(file);
        rethrow;
      } on UpdateDownloadException catch (e) {
        lastError = e;
        await _deleteQuietly(file);
        if (!e.retryable) rethrow;
      } catch (e) {
        lastError = e;
        await _deleteQuietly(file);
      }
      if (attempt < maxAttempts) {
        await Future<void>.delayed(Duration(seconds: attempt));
      }
    }
    throw UpdateDownloadException('Download failed after $maxAttempts attempts: $lastError');
  }

  Future<void> _downloadOnce(
    UpdateAsset asset,
    File file,
    DownloadCancelToken cancelToken,
    String? token,
    void Function(int received, int total) onProgress,
  ) async {
    final cleanToken = token?.trim();
    var uri = _initialUri(asset, cleanToken);
    HttpClientResponse? response;
    for (var redirects = 0; redirects <= 5; redirects++) {
      if (cancelToken.isCancelled) throw const UpdateCancelled();
      final response_ = await _open(uri, cleanToken);
      final status = response_.statusCode;
      if (status == HttpStatus.movedPermanently ||
          status == HttpStatus.movedTemporarily ||
          status == HttpStatus.temporaryRedirect ||
          status == HttpStatus.permanentRedirect) {
        final location = response_.headers.value(HttpHeaders.locationHeader);
        await response_.drain<void>();
        if (location == null || location.isEmpty) {
          throw const UpdateDownloadException('Download redirect was missing a location.');
        }
        uri = uri.resolve(location);
        response = null;
        continue;
      }
      response = response_;
      break;
    }
    if (response == null) {
      throw const UpdateDownloadException('Download redirected too many times.', retryable: false);
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      await response.drain<void>();
      throw const UpdateDownloadException(
        'Download requires authorized access. Add a read-only token in Settings.',
        retryable: false,
      );
    }
    if (response.statusCode == 404) {
      await response.drain<void>();
      throw const UpdateDownloadException('Release asset was not found.', retryable: false);
    }
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw UpdateDownloadException('Download failed (${response.statusCode}).');
    }

    final total = response.contentLength > 0 ? response.contentLength : asset.size;
    final sink = file.openWrite();
    var received = 0;
    try {
      await for (final chunk in response) {
        if (cancelToken.isCancelled) throw const UpdateCancelled();
        sink.add(chunk);
        received += chunk.length;
        onProgress(received, total);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    if (cancelToken.isCancelled) throw const UpdateCancelled();
    if (received == 0) {
      throw const UpdateDownloadException('Downloaded file was empty.');
    }
    if (total > 0 && received != total) {
      throw const UpdateDownloadException('Download was incomplete.');
    }
  }

  Uri _initialUri(UpdateAsset asset, String? token) {
    final useApi = token != null &&
        token.isNotEmpty &&
        asset.apiUrl.isNotEmpty &&
        _isTrusted(Uri.parse(asset.apiUrl));
    final uri = Uri.parse(useApi ? asset.apiUrl : asset.url);
    if (uri.scheme != 'https') {
      throw const UpdateDownloadException('Refusing a non-HTTPS download.', retryable: false);
    }
    return uri;
  }

  Future<HttpClientResponse> _open(Uri uri, String? token) async {
    final req = await _client.getUrl(uri);
    req.followRedirects = false;
    req.headers.set(HttpHeaders.userAgentHeader, 'Sonelix-Updater');
    req.headers.set(
      HttpHeaders.acceptHeader,
      uri.host == 'api.github.com' ? 'application/octet-stream' : '*/*',
    );
    if (token != null && token.isNotEmpty && _isTrusted(uri)) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    return req.close();
  }

  bool _isTrusted(Uri uri) {
    if (uri.scheme != 'https') return false;
    return uri.host == 'api.github.com' || uri.host == 'github.com';
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Best-effort cleanup only.
    }
  }
}
