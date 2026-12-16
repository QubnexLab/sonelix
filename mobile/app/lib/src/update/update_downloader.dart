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
    required void Function(int received, int total) onProgress,
  });
}

/// Streams a public release asset to disk with bounded retries and cancellation.
///
/// Every URL, including redirect targets, must be HTTPS. Redirects are followed
/// without adding credentials because public release assets need none.
class HttpApkDownloader implements ApkDownloader {
  final HttpClient _client;
  final int maxAttempts;

  HttpApkDownloader({HttpClient? client, this.maxAttempts = 3})
    : _client =
          client ??
          (HttpClient()
            ..connectionTimeout = const Duration(seconds: 15)
            ..idleTimeout = const Duration(seconds: 15));

  @override
  Future<String> download(
    UpdateAsset asset, {
    required String destPath,
    required DownloadCancelToken cancelToken,
    required void Function(int received, int total) onProgress,
  }) async {
    final file = File(destPath);
    await file.parent.create(recursive: true);
    Object? lastError;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      if (cancelToken.isCancelled) throw const UpdateCancelled();
      try {
        await _downloadOnce(asset, file, cancelToken, onProgress);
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
    throw UpdateDownloadException(
      'Download failed after $maxAttempts attempts: $lastError',
    );
  }

  Future<void> _downloadOnce(
    UpdateAsset asset,
    File file,
    DownloadCancelToken cancelToken,
    void Function(int received, int total) onProgress,
  ) async {
    var uri = _initialUri(asset);
    HttpClientResponse? response;
    for (var redirects = 0; redirects <= 5; redirects++) {
      if (cancelToken.isCancelled) throw const UpdateCancelled();
      final response_ = await _open(uri);
      final status = response_.statusCode;
      if (status == HttpStatus.movedPermanently ||
          status == HttpStatus.movedTemporarily ||
          status == HttpStatus.temporaryRedirect ||
          status == HttpStatus.permanentRedirect) {
        final location = response_.headers.value(HttpHeaders.locationHeader);
        await response_.drain<void>();
        if (location == null || location.isEmpty) {
          throw const UpdateDownloadException(
            'Download redirect was missing a location.',
          );
        }
        uri = uri.resolve(location);
        response = null;
        continue;
      }
      response = response_;
      break;
    }
    if (response == null) {
      throw const UpdateDownloadException(
        'Download redirected too many times.',
        retryable: false,
      );
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      await response.drain<void>();
      throw const UpdateDownloadException(
        'The release host denied the download. Try again later.',
        retryable: false,
      );
    }
    if (response.statusCode == 404) {
      await response.drain<void>();
      throw const UpdateDownloadException(
        'Release asset was not found.',
        retryable: false,
      );
    }
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw UpdateDownloadException(
        'Download failed (${response.statusCode}).',
      );
    }

    final total = response.contentLength > 0
        ? response.contentLength
        : asset.size;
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

  Uri _initialUri(UpdateAsset asset) {
    final uri = Uri.parse(asset.url);
    if (uri.scheme != 'https') {
      throw const UpdateDownloadException(
        'Refusing a non-HTTPS download.',
        retryable: false,
      );
    }
    return uri;
  }

  Future<HttpClientResponse> _open(Uri uri) async {
    if (uri.scheme != 'https') {
      throw const UpdateDownloadException(
        'Refusing a non-HTTPS download.',
        retryable: false,
      );
    }
    final req = await _client.getUrl(uri);
    req.followRedirects = false;
    req.headers.set(HttpHeaders.userAgentHeader, 'Sonelix-Updater');
    req.headers.set(
      HttpHeaders.acceptHeader,
      uri.host == 'api.github.com' ? 'application/octet-stream' : '*/*',
    );
    return req.close();
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Best-effort cleanup only.
    }
  }
}
