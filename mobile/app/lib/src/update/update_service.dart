import 'dart:convert';
import 'dart:io';

class UpdateAsset {
  final String name;
  final String url;
  final String apiUrl;
  final int id;
  final int size;
  const UpdateAsset({
    required this.name,
    required this.url,
    required this.apiUrl,
    required this.id,
    required this.size,
  });

  bool get isApk => name.toLowerCase().endsWith('.apk');
}

class UpdateRelease {
  final String tag;
  final String version;
  final String notes;
  final String htmlUrl;
  final bool prerelease;
  final List<UpdateAsset> assets;

  const UpdateRelease({
    required this.tag,
    required this.version,
    required this.notes,
    required this.htmlUrl,
    required this.prerelease,
    required this.assets,
  });

  static UpdateRelease? fromGitHubJson(Map<String, dynamic> json) {
    final tag = (json['tag_name'] as String? ?? '').trim();
    if (tag.isEmpty) return null;
    final version = tag.startsWith('v') ? tag.substring(1) : tag;
    final assets = <UpdateAsset>[];
    for (final a in (json['assets'] as List? ?? const [])) {
      if (a is Map) {
        final name = (a['name'] as String? ?? '').trim();
        final url = (a['browser_download_url'] as String? ?? '').trim();
        if (name.isEmpty || url.isEmpty) continue;
        assets.add(
          UpdateAsset(
            name: name,
            url: url,
            apiUrl: (a['url'] as String? ?? '').trim(),
            id: (a['id'] as num?)?.toInt() ?? 0,
            size: (a['size'] as num?)?.toInt() ?? 0,
          ),
        );
      }
    }
    return UpdateRelease(
      tag: tag,
      version: version,
      notes: (json['body'] as String? ?? '').trim(),
      htmlUrl: (json['html_url'] as String? ?? '').trim(),
      prerelease: json['prerelease'] == true,
      assets: assets,
    );
  }

  UpdateAsset? assetNamed(String name) {
    for (final a in assets) {
      if (a.name == name) return a;
    }
    return null;
  }

  /// Prefer the documented release asset name, then the versioned name, and
  /// only accept a generic APK when exactly one candidate exists.
  UpdateAsset? get apkAsset {
    final preferred = <String>[
      'Sonelix-Android-universal.apk',
      'Sonelix-$version-universal.apk',
    ];
    for (final name in preferred) {
      final asset = assetNamed(name);
      if (asset != null) return asset;
    }
    final apks = assets.where((a) => a.isApk).toList();
    return apks.length == 1 ? apks.single : null;
  }

  UpdateAsset? get sumsAsset {
    return assetNamed('SHA256SUMS.txt') ?? assetNamed('SHA256SUMS');
  }
}

class UpdateCheckResult {
  final UpdateRelease? latest;
  final bool updateAvailable;
  final String? error;

  const UpdateCheckResult({
    this.latest,
    required this.updateAvailable,
    this.error,
  });
}

abstract class ReleaseSource {
  Future<UpdateCheckResult> fetchLatest({
    required String currentVersion,
    bool includePrerelease = false,
  });
}

/// GitHub Releases source for the public Sonelix repository.
///
/// Release listing is unauthenticated. Only HTTPS GitHub API and release asset
/// URLs are accepted; no token is embedded, requested or stored.
class UpdateService implements ReleaseSource {
  final String owner;
  final String repo;
  final HttpClient _client;

  UpdateService({required this.owner, required this.repo, HttpClient? client})
    : _client =
          client ??
          (HttpClient()..connectionTimeout = const Duration(seconds: 10));

  @override
  Future<UpdateCheckResult> fetchLatest({
    required String currentVersion,
    bool includePrerelease = false,
  }) async {
    try {
      final releases = await _fetchReleaseList();
      if (releases == null || releases.isEmpty) {
        return const UpdateCheckResult(updateAvailable: false);
      }
      final latest = selectLatest(
        releases,
        includePrerelease: includePrerelease,
      );
      if (latest == null) {
        return const UpdateCheckResult(updateAvailable: false);
      }
      return UpdateCheckResult(
        latest: latest,
        updateAvailable: isNewer(latest.version, currentVersion),
      );
    } on UpdateServiceException catch (e) {
      return UpdateCheckResult(updateAvailable: false, error: e.message);
    } on SocketException {
      return const UpdateCheckResult(
        updateAvailable: false,
        error: 'Update check failed: no network connection.',
      );
    } catch (_) {
      return const UpdateCheckResult(
        updateAvailable: false,
        error: 'Update check failed. Try again later.',
      );
    }
  }

  /// Chooses the newest installable release for the selected channel.
  ///
  /// A candidate must ship both the APK and its checksum manifest; an update
  /// that cannot be verified is never offered.
  static UpdateRelease? selectLatest(
    Iterable<UpdateRelease> releases, {
    required bool includePrerelease,
  }) {
    UpdateRelease? latest;
    for (final release in releases) {
      if (release.prerelease && !includePrerelease) continue;
      if (release.apkAsset == null || release.sumsAsset == null) continue;
      if (latest == null || isNewer(release.version, latest.version)) {
        latest = release;
      }
    }
    return latest;
  }

  Future<List<UpdateRelease>?> _fetchReleaseList() async {
    final json = await _getJson(
      Uri.https('api.github.com', '/repos/$owner/$repo/releases', {
        'per_page': '30',
      }),
    );
    if (json is! List) return null;
    final releases = <UpdateRelease>[];
    for (final item in json) {
      if (item is! Map<String, dynamic>) continue;
      if (item['draft'] == true) continue;
      final release = UpdateRelease.fromGitHubJson(item);
      if (release != null) releases.add(release);
    }
    return releases;
  }

  Future<dynamic> _getJson(Uri uri) async {
    final req = await _client.getUrl(uri);
    req.headers.set(HttpHeaders.userAgentHeader, 'Sonelix-Updater');
    req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
    final res = await req.close();
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode == 403) {
      throw const UpdateServiceException(
        'GitHub rejected the update check. Try again later.',
      );
    }
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) {
      throw UpdateServiceException('Update check failed (${res.statusCode}).');
    }
    return jsonDecode(body);
  }

  /// The lowest version code that may replace [installedCode] for [releaseVersion].
  ///
  /// A release tag may carry a build number (`1.1.7+12`); when it does, the
  /// installed build must advance to at least that number. Otherwise any
  /// strictly newer build is accepted so a release cannot downgrade the app.
  static int requiredVersionCode(String releaseVersion, int installedCode) {
    final floor = installedCode + 1;
    final parts = releaseVersion.split('+');
    final releaseBuild = parts.length > 1
        ? int.tryParse(parts[1].trim())
        : null;
    return releaseBuild != null && releaseBuild > floor ? releaseBuild : floor;
  }

  static bool isNewer(String latest, String current) {
    final a = _semantic(latest);
    final b = _semantic(current);
    for (var i = 0; i < 3; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av > bv) return true;
      if (av < bv) return false;
    }
    final latestBuild = _build(latest);
    final currentBuild = _build(current);
    if (latestBuild != null && currentBuild != null) {
      return latestBuild > currentBuild;
    }
    return false;
  }

  static List<int> _semantic(String version) {
    final core = version.split('+').first.split('-').first.trim();
    return core.split('.').map((p) => int.tryParse(p.trim()) ?? 0).toList();
  }

  static int? _build(String version) {
    final parts = version.split('+');
    if (parts.length < 2) return null;
    return int.tryParse(parts[1].trim());
  }

  /// Parses the raw `SHA256SUMS.txt` asset.
  ///
  /// Release manifests are UTF-8 without a BOM, one `hash  filename` line per
  /// artifact. A UTF-16 BOM is decoded so a manifest produced by a Windows
  /// toolchain can still be inspected, but the layout is still validated line
  /// by line and never relaxed.
  static Sha256Manifest parseSha256ManifestBytes(List<int> bytes) {
    if (bytes.isEmpty) {
      return const Sha256Manifest(
        entries: {},
        nonEmptyLines: 0,
        malformedLines: 0,
      );
    }
    String contents;
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      contents = _decodeUtf8(bytes.sublist(3));
    } else if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      contents = _decodeUtf16(bytes.sublist(2), littleEndian: true);
    } else if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      contents = _decodeUtf16(bytes.sublist(2), littleEndian: false);
    } else {
      contents = _decodeUtf8(bytes);
    }
    return parseSha256Manifest(contents);
  }

  static String _decodeUtf8(List<int> bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      throw const FormatException(
        'SHA256SUMS.txt is not valid UTF-8 text, so the update cannot be verified.',
      );
    }
  }

  static String _decodeUtf16(List<int> bytes, {required bool littleEndian}) {
    final units = <int>[];
    for (var i = 0; i + 1 < bytes.length; i += 2) {
      units.add(
        littleEndian
            ? bytes[i] | (bytes[i + 1] << 8)
            : (bytes[i] << 8) | bytes[i + 1],
      );
    }
    return String.fromCharCodes(units);
  }

  /// Parses manifest text into per-file SHA-256 entries.
  static Sha256Manifest parseSha256Manifest(String contents) {
    final entries = <String, String>{};
    var nonEmpty = 0;
    var malformed = 0;
    for (final rawLine in const LineSplitter().convert(contents)) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      nonEmpty++;
      final match = RegExp(r'^([a-fA-F0-9]{64})\s+\*?(.+)$').firstMatch(line);
      if (match == null) {
        malformed++;
        continue;
      }
      final name = match.group(2)!.trim().split('/').last;
      entries.putIfAbsent(name, () => match.group(1)!.toLowerCase());
    }
    return Sha256Manifest(
      entries: entries,
      nonEmptyLines: nonEmpty,
      malformedLines: malformed,
    );
  }

  /// Returns the lowercase SHA-256 for [assetName], or null when absent or malformed.
  static String? parseSha256SumFile(String contents, String assetName) {
    return parseSha256Manifest(contents).hashFor(assetName);
  }
}

/// A parsed `SHA256SUMS.txt` manifest with diagnostics for error messages.
class Sha256Manifest {
  final Map<String, String> entries;
  final int nonEmptyLines;
  final int malformedLines;

  const Sha256Manifest({
    required this.entries,
    required this.nonEmptyLines,
    required this.malformedLines,
  });

  String? hashFor(String assetName) => entries[assetName];

  /// A user-facing explanation for why [assetName] cannot be verified.
  String describeMissing(String assetName) {
    if (nonEmptyLines == 0) {
      return 'The release checksum file (SHA256SUMS.txt) is empty, so the update cannot be verified.';
    }
    if (entries.isEmpty) {
      return 'The release checksum file (SHA256SUMS.txt) is malformed: none of its '
          '$nonEmptyLines non-empty lines look like "<64-character sha256>  <filename>". '
          'The update was rejected.';
    }
    if (malformedLines > 0) {
      return 'The release checksum file (SHA256SUMS.txt) does not list $assetName '
          '($malformedLines of $nonEmptyLines lines were malformed). The update was rejected.';
    }
    return 'The release checksum file (SHA256SUMS.txt) does not list $assetName. '
        'It lists: ${entries.keys.join(', ')}. The update was rejected.';
  }
}

class UpdateServiceException implements Exception {
  final String message;
  const UpdateServiceException(this.message);
  @override
  String toString() => message;
}

