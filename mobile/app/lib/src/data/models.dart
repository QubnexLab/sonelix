/// Typed JSON models for the ytm-rs engine API.
///
/// These models mirror the Rust structures serialized by the engine.
/// All parsing is tolerant: missing fields get sensible defaults, unknown
/// fields are ignored. Never use `!` or throw on parse failure.
library;


/// Base response wrapper from the engine.
class EngineResponse {
  final bool ok;
  final dynamic data;
  final String? error;

  const EngineResponse({
    required this.ok,
    this.data,
    this.error,
  });

  factory EngineResponse.fromJson(Map<String, dynamic> json) {
    return EngineResponse(
      ok: json['ok'] == true,
      data: json['data'],
      error: json['error'] as String?,
    );
  }

  bool get isSuccess => ok && error == null;

  T? getData<T>(T Function(dynamic) converter) {
    if (!isSuccess || data == null) return null;
    try {
      return converter(data);
    } catch (_) {
      return null;
    }
  }
}

/// Thumbnail image with dimensions.
class Thumb {
  final String url;
  final int width;
  final int height;

  const Thumb({
    required this.url,
    required this.width,
    required this.height,
  });

  factory Thumb.fromJson(Map<String, dynamic> json) {
    return Thumb(
      url: json['url'] as String? ?? '',
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'url': url,
    'width': width,
    'height': height,
  };

  /// Returns the best thumbnail URL for the given minimum pixel size.
  String bestUrlForSize(int minPx) {
    // The engine already provides appropriately sized thumbnails,
    // but we can also use Google's image CDN sizing.
    if (url.contains('googleusercontent.com') || url.contains('ggpht.com')) {
      final idx = url.lastIndexOf('=');
      if (idx > 0) {
        final base = url.substring(0, idx);
        final opts = url.substring(idx + 1);
        final crop = opts.contains('p') || opts.contains('c');
        return '$base=w$minPx-h$minPx${crop ? '-p' : ''}-l90-rj';
      }
    }
    return url;
  }
}

/// A clickable link (artist, album, playlist).
class Link {
  final String name;
  final String? id;

  const Link({required this.name, this.id});

  factory Link.fromJson(Map<String, dynamic> json) {
    return Link(
      name: json['name'] as String? ?? '',
      id: json['id'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    if (id != null) 'id': id,
  };
}

/// A playable track/song.
class Track {
  final String id;
  final String title;
  final List<Link> artists;
  final Link? album;
  final int? duration; // seconds
  final List<Thumb> thumbs;
  final int? trackNumber;
  final int? plays;
  final bool musicVideo;
  final bool video;
  final bool explicit;
  final String? standsFor;

  const Track({
    required this.id,
    required this.title,
    required this.artists,
    this.album,
    this.duration,
    required this.thumbs,
    this.trackNumber,
    this.plays,
    this.musicVideo = false,
    this.video = false,
    this.explicit = false,
    this.standsFor,
  });

  factory Track.fromJson(Map<String, dynamic> json) {
    return Track(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      artists: (json['artists'] as List?)
              ?.map((e) => Link.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      album: json['album'] != null
          ? Link.fromJson(json['album'] as Map<String, dynamic>)
          : null,
      duration: (json['duration'] as num?)?.toInt(),
      thumbs: (json['thumbs'] as List?)
              ?.map((e) => Thumb.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      trackNumber: (json['track_nr'] as num?)?.toInt(),
      plays: (json['plays'] as num?)?.toInt(),
      musicVideo: json['music_video'] == true,
      video: json['video'] == true,
      explicit: json['explicit'] == true,
      standsFor: json['stands_for'] as String?,
    );
  }

  String get artistLine => artists.map((a) => a.name).join(', ');

  bool get hasVideo => video || musicVideo;

  String? get firstArtistId => artists.isNotEmpty ? artists.first.id : null;

  String? get thumbnailUrl {
    if (thumbs.isEmpty) return null;
    // Prefer a reasonably sized thumbnail
    final sorted = List<Thumb>.from(thumbs)
      ..sort((a, b) => a.width.compareTo(b.width));
    for (final thumb in sorted) {
      if (thumb.width >= 200) return thumb.url;
    }
    return sorted.last.url;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artists': artists.map((a) => a.toJson()).toList(),
    if (album != null) 'album': album!.toJson(),
    if (duration != null) 'duration': duration,
    'thumbs': thumbs.map((t) => t.toJson()).toList(),
    if (trackNumber != null) 'track_nr': trackNumber,
    if (plays != null) 'plays': plays,
    if (musicVideo) 'music_video': true,
    if (video) 'video': true,
    if (explicit) 'explicit': true,
    if (standsFor != null) 'stands_for': standsFor,
  };
}

/// What a card or shelf item opens.
enum TargetType { song, album, playlist, artist }

class CardTarget {
  final TargetType type;
  final Track? track;
  final String? id;

  const CardTarget._({required this.type, this.track, this.id});

  factory CardTarget.fromJson(dynamic json) {
    if (json is Map<String, dynamic>) {
      if (json.containsKey('Song')) {
        return CardTarget._(
          type: TargetType.song,
          track: Track.fromJson(json['Song'] as Map<String, dynamic>),
        );
      }
      if (json.containsKey('Album')) {
        return CardTarget._(type: TargetType.album, id: json['Album'] as String?);
      }
      if (json.containsKey('Playlist')) {
        return CardTarget._(type: TargetType.playlist, id: json['Playlist'] as String?);
      }
      if (json.containsKey('Artist')) {
        return CardTarget._(type: TargetType.artist, id: json['Artist'] as String?);
      }
    }
    return const CardTarget._(type: TargetType.song, track: null, id: null);
  }
}

/// A card item (album, playlist, artist, etc.).
class CardItem {
  final String title;
  final String subtitle;
  final List<Thumb> thumbs;
  final CardTarget target;
  final bool round;
  final List<Link> links;
  final String? album;

  const CardItem({
    required this.title,
    required this.subtitle,
    required this.thumbs,
    required this.target,
    this.round = false,
    required this.links,
    this.album,
  });

  factory CardItem.fromJson(Map<String, dynamic> json) {
    return CardItem(
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String? ?? '',
      thumbs: (json['thumbs'] as List?)
              ?.map((e) => Thumb.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      target: CardTarget.fromJson(json['target']),
      round: json['round'] == true,
      links: (json['links'] as List?)
              ?.map((e) => Link.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      album: json['album'] as String?,
    );
  }

  String? get thumbnailUrl {
    if (thumbs.isEmpty) return null;
    final sorted = List<Thumb>.from(thumbs)
      ..sort((a, b) => a.width.compareTo(b.width));
    for (final thumb in sorted) {
      if (thumb.width >= 200) return thumb.url;
    }
    return sorted.last.url;
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'subtitle': subtitle,
    'thumbs': thumbs.map((t) => t.toJson()).toList(),
    'target': target,
    'round': round,
    'links': links.map((l) => l.toJson()).toList(),
    if (album != null) 'album': album,
  };
}

/// A shelf (horizontal row or grid of items).
enum ShelfKindType { cards, songs }

class ShelfKind {
  final ShelfKindType type;
  final List<CardItem>? cards;
  final List<Track>? tracks;
  final int? rows;

  const ShelfKind.cards(this.cards) : type = ShelfKindType.cards, tracks = null, rows = null;

  const ShelfKind.songs(this.tracks, {this.rows = 4})
      : type = ShelfKindType.songs,
        cards = null;

  factory ShelfKind.fromJson(Map<String, dynamic> json) {
    if (json.containsKey('Cards')) {
      final cards = (json['Cards'] as List?)
              ?.map((e) => CardItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [];
      return ShelfKind.cards(cards);
    }
    if (json.containsKey('Songs')) {
      final tracks = (json['Songs'] as Map?)?['tracks'] as List?;
      final rows = (json['Songs'] as Map?)?['rows'] as int?;
      return ShelfKind.songs(
        (tracks
                ?.map((e) => Track.fromJson(e as Map<String, dynamic>))
                .toList() ??
            []),
        rows: rows,
      );
    }
    return const ShelfKind.cards([]);
  }
}

/// A shelf/section on the home page.
class Shelf {
  final String title;
  final String? strapline;
  final String? strapThumb;
  final bool own;
  final ShelfKind kind;

  const Shelf({
    required this.title,
    this.strapline,
    this.strapThumb,
    this.own = false,
    required this.kind,
  });

  factory Shelf.fromJson(Map<String, dynamic> json) {
    return Shelf(
      title: json['title'] as String? ?? '',
      strapline: json['strapline'] as String?,
      strapThumb: json['strap_thumb'] as String?,
      own: json['own'] == true,
      kind: ShelfKind.fromJson(json['kind'] as Map<String, dynamic>),
    );
  }

  bool get isSongRows => kind.type == ShelfKindType.songs;
  bool get isCards => kind.type == ShelfKindType.cards;

  List<Track> get tracks => kind.tracks ?? [];
  List<CardItem> get cards => kind.cards ?? [];
}

/// A mood/genre chip.
class Chip {
  final String title;
  final String? params;
  final bool selected;

  const Chip({required this.title, this.params, this.selected = false});

  factory Chip.fromJson(Map<String, dynamic> json) {
    return Chip(
      title: json['title'] as String? ?? '',
      params: json['params'] as String?,
      selected: json['selected'] == true,
    );
  }
}

/// Home page response.
class HomePage {
  final List<Chip> chips;
  final List<Shelf> shelves;
  final String? continuation;

  const HomePage({
    required this.chips,
    required this.shelves,
    this.continuation,
  });

  factory HomePage.fromJson(Map<String, dynamic> json) {
    return HomePage(
      chips: (json['chips'] as List?)
              ?.map((e) => Chip.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      shelves: (json['shelves'] as List?)
              ?.map((e) => Shelf.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      continuation: json['continuation'] as String?,
    );
  }
}

/// Mood/genre DTOs.
class MoodDto {
  final String title;
  final String params;
  final int color;

  const MoodDto({required this.title, required this.params, required this.color});

  factory MoodDto.fromJson(Map<String, dynamic> json) {
    return MoodDto(
      title: json['title'] as String? ?? '',
      params: json['params'] as String? ?? '',
      color: (json['color'] as num?)?.toInt() ?? 0,
    );
  }
}

class MoodGroupDto {
  final String title;
  final List<MoodDto> moods;

  const MoodGroupDto({required this.title, required this.moods});

  factory MoodGroupDto.fromJson(Map<String, dynamic> json) {
    return MoodGroupDto(
      title: json['title'] as String? ?? '',
      moods: (json['moods'] as List?)
              ?.map((e) => MoodDto.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

class MoodPage {
  final String params;
  final String title;
  final List<Shelf> shelves;

  const MoodPage({
    required this.params,
    required this.title,
    required this.shelves,
  });

  factory MoodPage.fromJson(Map<String, dynamic> json) {
    return MoodPage(
      params: json['params'] as String? ?? '',
      title: json['title'] as String? ?? '',
      shelves: (json['shelves'] as List?)
              ?.map((e) => Shelf.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

/// Search response.
class SearchResult {
  final List<Track> tracks;
  final List<CardItem> cards;
  final String? continuation;

  const SearchResult({
    required this.tracks,
    required this.cards,
    this.continuation,
  });

  factory SearchResult.fromJson(Map<String, dynamic> json) {
    return SearchResult(
      tracks: (json['tracks'] as List?)
              ?.map((e) => Track.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      cards: (json['cards'] as List?)
              ?.map((e) => CardItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      continuation: json['continuation'] as String?,
    );
  }
}

/// Search suggestions.
class SuggestionDto {
  final String text;
  final String? forget;

  const SuggestionDto({required this.text, this.forget});

  factory SuggestionDto.fromJson(Map<String, dynamic> json) {
    return SuggestionDto(
      text: json['text'] as String? ?? '',
      forget: json['forget'] as String?,
    );
  }
}

class SuggestionsResult {
  final List<SuggestionDto> terms;
  final List<CardItem> hits;

  const SuggestionsResult({required this.terms, required this.hits});

  factory SuggestionsResult.fromJson(Map<String, dynamic> json) {
    return SuggestionsResult(
      terms: (json['terms'] as List?)
              ?.map((e) => SuggestionDto.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      hits: (json['hits'] as List?)
              ?.map((e) => CardItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

/// Sort option for collections.
class SortDto {
  final String name;
  final bool on;
  final bool manual;

  const SortDto({required this.name, required this.on, required this.manual});

  factory SortDto.fromJson(Map<String, dynamic> json) {
    return SortDto(
      name: json['name'] as String? ?? '',
      on: json['on'] == true,
      manual: json['manual'] == true,
    );
  }
}

/// Collection page (album, playlist, artist releases).
class CollectionPage {
  final String id;
  final bool isAlbum;
  final bool isShow;
  final String? saveId;
  final String? mix;
  final String title;
  final String subtitle;
  final String byline;
  final List<Link> artists;
  final String? description;
  final List<Thumb> thumbs;
  final List<Track> tracks;
  final int? count;
  final bool owned;
  final List<SortDto> sorts;

  const CollectionPage({
    required this.id,
    required this.isAlbum,
    required this.isShow,
    this.saveId,
    this.mix,
    required this.title,
    required this.subtitle,
    required this.byline,
    required this.artists,
    this.description,
    required this.thumbs,
    required this.tracks,
    this.count,
    required this.owned,
    required this.sorts,
  });

  factory CollectionPage.fromJson(Map<String, dynamic> json) {
    return CollectionPage(
      id: json['id'] as String? ?? '',
      isAlbum: json['is_album'] == true,
      isShow: json['is_show'] == true,
      saveId: json['save_id'] as String?,
      mix: json['mix'] as String?,
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String? ?? '',
      byline: json['byline'] as String? ?? '',
      artists: (json['artists'] as List?)
              ?.map((e) => Link.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      description: json['description'] as String?,
      thumbs: (json['thumbs'] as List?)
              ?.map((e) => Thumb.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      tracks: (json['tracks'] as List?)
              ?.map((e) => Track.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      count: (json['count'] as num?)?.toInt(),
      owned: json['owned'] == true,
      sorts: (json['sorts'] as List?)
              ?.map((e) => SortDto.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  String? get thumbnailUrl {
    if (thumbs.isEmpty) return null;
    final sorted = List<Thumb>.from(thumbs)
      ..sort((a, b) => a.width.compareTo(b.width));
    for (final thumb in sorted) {
      if (thumb.width >= 300) return thumb.url;
    }
    return sorted.last.url;
  }
}

/// Artist release section.
class ReleaseDto {
  final String title;
  final List<CardItem> cards;

  const ReleaseDto({required this.title, required this.cards});

  factory ReleaseDto.fromJson(Map<String, dynamic> json) {
    return ReleaseDto(
      title: json['title'] as String? ?? '',
      cards: (json['cards'] as List?)
              ?.map((e) => CardItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

/// Artist page.
class ArtistPage {
  final String id;
  final String name;
  final List<Thumb> banner;
  final int? subscribers;
  final int? monthlyAudience;
  final bool subscribed;
  final String? channelId;
  final String? mix;
  final String? description;
  final List<Track> top;
  final String? topPlaylist;
  final List<ReleaseDto> releases;
  final List<CardItem> videos;
  final List<CardItem> library;
  final List<CardItem> playlists;
  final List<CardItem> similar;

  const ArtistPage({
    required this.id,
    required this.name,
    required this.banner,
    this.subscribers,
    this.monthlyAudience,
    required this.subscribed,
    this.channelId,
    this.mix,
    this.description,
    required this.top,
    this.topPlaylist,
    required this.releases,
    required this.videos,
    required this.library,
    required this.playlists,
    required this.similar,
  });

  factory ArtistPage.fromJson(Map<String, dynamic> json) {
    return ArtistPage(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      banner: (json['banner'] as List?)
              ?.map((e) => Thumb.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      subscribers: (json['subscribers'] as num?)?.toInt(),
      monthlyAudience: (json['monthly_audience'] as num?)?.toInt(),
      subscribed: json['subscribed'] == true,
      channelId: json['channel_id'] as String?,
      mix: json['mix'] as String?,
      description: json['description'] as String?,
      top: (json['top'] as List?)
              ?.map((e) => Track.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      topPlaylist: json['top_playlist'] as String?,
      releases: (json['releases'] as List?)
              ?.map((e) => ReleaseDto.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      videos: (json['videos'] as List?)
              ?.map((e) => CardItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      library: (json['library'] as List?)
              ?.map((e) => CardItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      playlists: (json['playlists'] as List?)
              ?.map((e) => CardItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      similar: (json['similar'] as List?)
              ?.map((e) => CardItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  String? get bannerUrl {
    if (banner.isEmpty) return null;
    final sorted = List<Thumb>.from(banner)
      ..sort((a, b) => a.width.compareTo(b.width));
    for (final thumb in sorted) {
      if (thumb.width >= 1000) return thumb.url;
    }
    return sorted.last.url;
  }
}

/// Library response.
class LibraryDto {
  final bool signedIn;
  final String? name;
  final String? photo;
  final List<Track> songs;
  final List<CardItem> playlists;
  final List<CardItem> albums;
  final List<CardItem> artists;
  final List<Track> history;
  final List<Track> uploads;

  const LibraryDto({
    required this.signedIn,
    this.name,
    this.photo,
    required this.songs,
    required this.playlists,
    required this.albums,
    required this.artists,
    required this.history,
    required this.uploads,
  });

  factory LibraryDto.fromJson(Map<String, dynamic> json) {
    return LibraryDto(
      signedIn: json['signed_in'] == true,
      name: json['name'] as String?,
      photo: json['photo'] as String?,
      songs: (json['songs'] as List?)
              ?.map((e) => Track.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      playlists: (json['playlists'] as List?)
              ?.map((e) => CardItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      albums: (json['albums'] as List?)
              ?.map((e) => CardItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      artists: (json['artists'] as List?)
              ?.map((e) => CardItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      history: (json['history'] as List?)
              ?.map((e) => Track.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      uploads: (json['uploads'] as List?)
              ?.map((e) => Track.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

/// Stream resolution response.
class StreamDto {
  final String url;
  final int size;
  final int durationMs;
  final double? loudnessDb;
  final bool opus;
  final String userAgent;

  const StreamDto({
    required this.url,
    required this.size,
    required this.durationMs,
    this.loudnessDb,
    required this.opus,
    required this.userAgent,
  });

  factory StreamDto.fromJson(Map<String, dynamic> json) {
    return StreamDto(
      url: json['url'] as String? ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
      durationMs: (json['duration_ms'] as num?)?.toInt() ?? 0,
      loudnessDb: (json['loudness_db'] as num?)?.toDouble(),
      opus: json['opus'] == true,
      userAgent: json['user_agent'] as String? ?? '',
    );
  }
}

/// Lyrics response.
class LyricsLineDto {
  final int startMs;
  final int durMs;
  final String text;
  final bool instrumental;

  const LyricsLineDto({
    required this.startMs,
    required this.durMs,
    required this.text,
    required this.instrumental,
  });

  factory LyricsLineDto.fromJson(Map<String, dynamic> json) {
    return LyricsLineDto(
      startMs: (json['start_ms'] as num?)?.toInt() ?? 0,
      durMs: (json['dur_ms'] as num?)?.toInt() ?? 0,
      text: json['text'] as String? ?? '',
      instrumental: json['instrumental'] == true,
    );
  }
}

class LyricsDto {
  final String source;
  final bool synced;
  final List<LyricsLineDto> lines;
  final String? plain;

  const LyricsDto({
    required this.source,
    required this.synced,
    required this.lines,
    this.plain,
  });

  factory LyricsDto.fromJson(Map<String, dynamic> json) {
    return LyricsDto(
      source: json['source'] as String? ?? '',
      synced: json['synced'] == true,
      lines: (json['lines'] as List?)
              ?.map((e) => LyricsLineDto.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      plain: json['plain'] as String?,
    );
  }
}

/// Account info.
class AccountDto {
  final String? name;
  final String? photo;

  const AccountDto({this.name, this.photo});

  factory AccountDto.fromJson(Map<String, dynamic> json) {
    return AccountDto(
      name: json['name'] as String?,
      photo: json['photo'] as String?,
    );
  }
}

/// Radio/mix response.
class RadioDto {
  final List<Track> tracks;
  final String? continuation;

  const RadioDto({required this.tracks, this.continuation});

  factory RadioDto.fromJson(Map<String, dynamic> json) {
    return RadioDto(
      tracks: (json['tracks'] as List?)
              ?.map((e) => Track.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      continuation: json['continuation'] as String?,
    );
  }
}
