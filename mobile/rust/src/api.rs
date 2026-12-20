//! The engine's Flutter-facing API.
//!
//! Every call runs on the shared upstream engine (`ytmapi`, `ytm`, `innertube`,
//! `webmusic`, `lyrics`), so search, pages, account actions and stream resolution are
//! the same implementations the desktop app uses. Values cross the bridge as JSON for
//! rich page data and as plain primitives for status: mirroring YouTube Music's whole
//! type graph in Dart would freeze it in place, while `model.rs` already defines and
//! version-tags this data for the desktop app.
//!
//! Playback itself is not here. The platform player owns audio output; this module
//! resolves the authorized stream URL and the player's headers.

use std::path::PathBuf;
use std::sync::OnceLock;

use anyhow::{Result, anyhow};
use serde::Serialize;
use serde_json::json;

use crate::innertube::{self, Want};
use crate::jsc::Solver;
use crate::locale::Locale;
use crate::lyrics;
use crate::model;
use crate::webmusic;
use crate::ytm;
use crate::ytmapi::Api;

/// The process-wide engine: one account, one solver, one data directory.
struct Core {
    api: Api,
    solver: Solver,
    data_dir: PathBuf,
}

static CORE: OnceLock<Core> = OnceLock::new();

fn core() -> Result<&'static Core> {
    CORE.get().ok_or_else(|| anyhow!("the engine is not initialized"))
}

fn authorized(api: &Api, requested: bool) -> bool {
    requested && api.account().is_some()
}

/// Prepare the engine. `data_dir` is the app's private support directory; the session
/// itself is not written there (see [`sign_in`]) and is kept by the platform store.
pub fn init(data_dir: String, hl: Option<String>, gl: Option<String>, restricted: bool) -> Result<()> {
    let dir = PathBuf::from(data_dir);
    std::fs::create_dir_all(&dir)?;
    let locale = Locale::from_codes(hl.as_deref(), gl.as_deref());
    if let Some(core) = CORE.get() {
        core.api.set_locale(locale);
        core.api.set_restricted(restricted);
        return Ok(());
    }
    crate::i18n::init(None);
    crate::proxy::init(&dir);
    log::set_max_level(log::LevelFilter::Info);
    let core = Core { api: Api::new(&dir), solver: Solver::new(&dir), data_dir: dir };
    core.api.set_persist(false);
    core.api.set_locale(locale);
    core.api.set_restricted(restricted);
    let _ = CORE.set(core);
    Ok(())
}

/// Whether [`init`] has run.
pub fn is_initialized() -> bool {
    CORE.get().is_some()
}

/// The private support directory the engine was given.
pub fn data_dir() -> Result<String> {
    Ok(core()?.data_dir.to_string_lossy().into_owned())
}

/// Set YouTube's interface language and the country whose catalog is asked for.
pub fn set_locale(hl: String, gl: String) -> Result<()> {
    core()?.api.set_locale(Locale::from_codes(Some(&hl), Some(&gl)));
    Ok(())
}

/// YouTube's Restricted Mode: leave out explicit songs and other mature material.
pub fn set_restricted(on: bool) -> Result<()> {
    core()?.api.set_restricted(on);
    Ok(())
}

#[derive(Serialize)]
struct AccountDto {
    name: Option<String>,
    photo: Option<String>,
}

/// Whether the account's requests go signed in.
pub fn is_signed_in() -> Result<bool> {
    Ok(core()?.api.account().is_some())
}

/// Check a `youtube.com` cookie with YouTube and sign in for this run. The cookie is
/// kept by the platform's secure store (Android Keystore / iOS Keychain) in the Flutter
/// layer; the engine only holds it in memory.
pub async fn sign_in(cookie: String) -> Result<String> {
    let api = &core()?.api;
    let session = api.session_from_cookie(&cookie).await?;
    api.sign_in_memory(session);
    let (name, photo) = ytm::account(api).await.unwrap_or((None, None));
    Ok(serde_json::to_string(&AccountDto { name, photo })?)
}

/// Restore the session kept in the platform store after a start. Same check as
/// [`sign_in`]; a revoked cookie fails and the caller clears its store.
pub async fn restore_session(cookie: String) -> Result<String> {
    sign_in(cookie).await
}

/// Forget the session in this run. The Flutter layer clears the platform store.
pub fn sign_out() -> Result<()> {
    core()?.api.sign_out();
    ytm::forget_library_toggles();
    Ok(())
}

/// The signed-in account's name and photo, if there is one.
pub async fn account() -> Result<Option<String>> {
    let api = &core()?.api;
    if api.account().is_none() {
        return Ok(None);
    }
    let (name, photo) = ytm::account(api).await?;
    Ok(Some(serde_json::to_string(&AccountDto { name, photo })?))
}

#[derive(Serialize)]
struct HomeDto<'a> {
    chips: &'a [model::Chip],
    shelves: &'a [model::Shelf],
    continuation: Option<&'a str>,
}

/// The home feed: mood chips, shelves of cards and rows.
pub async fn home(params: Option<String>, auth: bool) -> Result<String> {
    let api = &core()?.api;
    let page = ytm::home(api, params.as_deref(), authorized(api, auth)).await?;
    Ok(serde_json::to_string(&HomeDto {
        chips: &page.chips,
        shelves: &page.shelves,
        continuation: page.continuation.as_deref(),
    })?)
}

/// The next page of the home feed.
pub async fn home_more(token: String, auth: bool) -> Result<String> {
    let api = &core()?.api;
    let page = ytm::home_more(api, &token, authorized(api, auth)).await?;
    Ok(serde_json::to_string(&HomeDto {
        chips: &page.chips,
        shelves: &page.shelves,
        continuation: page.continuation.as_deref(),
    })?)
}

#[derive(Serialize)]
struct MoodDto {
    title: String,
    params: String,
    color: u32,
}

#[derive(Serialize)]
struct MoodGroupDto {
    title: String,
    moods: Vec<MoodDto>,
}

/// The moods and genres index.
pub async fn moods(auth: bool) -> Result<String> {
    let api = &core()?.api;
    let groups = ytm::moods(api, authorized(api, auth)).await?;
    let groups: Vec<MoodGroupDto> = groups
        .into_iter()
        .map(|g| MoodGroupDto {
            title: g.title,
            moods: g.moods.into_iter().map(|m| MoodDto { title: m.title, params: m.params, color: m.color }).collect(),
        })
        .collect();
    Ok(serde_json::to_string(&groups)?)
}

#[derive(Serialize)]
struct MoodPageDto<'a> {
    params: &'a str,
    title: &'a str,
    shelves: &'a [model::Shelf],
}

/// One mood's page: shelves of playlists.
pub async fn mood(params: String, auth: bool) -> Result<String> {
    let api = &core()?.api;
    let page = ytm::mood(api, &params, authorized(api, auth)).await?;
    Ok(serde_json::to_string(&MoodPageDto { params: &page.params, title: &page.title, shelves: &page.shelves })?)
}

#[derive(Serialize)]
struct SearchDto {
    tracks: Vec<model::Track>,
    cards: Vec<model::Card>,
    continuation: Option<String>,
}

/// Search one section. `filter` is `songs`, `videos`, `albums`, `artists`,
/// `playlists`, `community`, `podcasts` or `episodes`.
pub async fn search(query: String, filter: String, auth: bool) -> Result<String> {
    let api = &core()?.api;
    let auth = authorized(api, auth);
    let result = match filter.as_str() {
        "videos" => {
            let page = ytm::search_videos_page(api, &query, auth).await?;
            SearchDto { tracks: page.tracks, cards: Vec::new(), continuation: page.continuation }
        }
        "albums" | "artists" | "playlists" | "community" | "podcasts" => {
            let cards = ytm::search_cards(api, &query, search_filter(&filter), auth).await?;
            SearchDto { tracks: Vec::new(), cards, continuation: None }
        }
        "episodes" => {
            let tracks = ytm::search_episodes(api, &query, auth).await?;
            SearchDto { tracks, cards: Vec::new(), continuation: None }
        }
        _ => {
            let page = ytm::search_songs_page(api, &query, auth).await?;
            SearchDto { tracks: page.tracks, cards: Vec::new(), continuation: page.continuation }
        }
    };
    Ok(serde_json::to_string(&result)?)
}

fn search_filter(name: &str) -> ytm::Filter {
    match name {
        "albums" => ytm::Filter::Albums,
        "artists" => ytm::Filter::Artists,
        "playlists" => ytm::Filter::Playlists,
        "community" => ytm::Filter::Community,
        "podcasts" => ytm::Filter::Podcasts,
        "episodes" => ytm::Filter::Episodes,
        "videos" => ytm::Filter::Videos,
        _ => ytm::Filter::Songs,
    }
}

/// The next page of a song or video search.
pub async fn search_more(token: String, auth: bool) -> Result<String> {
    let api = &core()?.api;
    let page = ytm::search_more(api, &token, authorized(api, auth)).await?;
    Ok(serde_json::to_string(&SearchDto { tracks: page.tracks, cards: Vec::new(), continuation: page.continuation })?)
}

#[derive(Serialize)]
struct SuggestionDto {
    text: String,
    forget: Option<String>,
}

#[derive(Serialize)]
struct SuggestionsDto {
    terms: Vec<SuggestionDto>,
    hits: Vec<model::Card>,
}

/// Search terms and likely hits for what has been typed so far.
pub async fn suggestions(input: String, auth: bool) -> Result<String> {
    let api = &core()?.api;
    let (terms, hits) = ytm::suggestions(api, &input, authorized(api, auth)).await?;
    Ok(serde_json::to_string(&SuggestionsDto {
        terms: terms.into_iter().map(|s| SuggestionDto { text: s.text, forget: s.forget }).collect(),
        hits,
    })?)
}

#[derive(Serialize)]
struct SortDto<'a> {
    name: &'a str,
    on: bool,
    manual: bool,
}

#[derive(Serialize)]
struct CollectionDto<'a> {
    id: &'a str,
    is_album: bool,
    is_show: bool,
    save_id: Option<&'a str>,
    mix: Option<&'a str>,
    title: &'a str,
    subtitle: &'a str,
    byline: String,
    artists: &'a [model::Link],
    description: Option<&'a str>,
    thumbs: &'a [model::Thumb],
    tracks: &'a [model::Track],
    count: Option<u64>,
    owned: bool,
    sorts: Vec<SortDto<'a>>,
}

fn collection_json(collection: &crate::backend::Collection) -> Result<String> {
    Ok(serde_json::to_string(&CollectionDto {
        id: &collection.id,
        is_album: collection.is_album,
        is_show: collection.is_show(),
        save_id: collection.save_id.as_deref(),
        mix: collection.mix.as_deref(),
        title: &collection.title,
        subtitle: &collection.subtitle,
        byline: collection.byline(),
        artists: &collection.artists,
        description: collection.description.as_deref(),
        thumbs: &collection.thumbs,
        tracks: &collection.tracks,
        count: collection.count,
        owned: collection.owned,
        sorts: collection.sorts.iter().map(|s| SortDto { name: &s.name, on: s.on, manual: s.manual }).collect(),
    })?)
}

/// An album's page.
pub async fn album(id: String) -> Result<String> {
    let api = &core()?.api;
    let collection = ytm::album(api, &id).await?;
    collection_json(&collection)
}

/// A playlist's page, including Liked Music (`FEmusic_liked_videos`) and mixes.
pub async fn playlist(id: String, auth: bool, limit: Option<u32>) -> Result<String> {
    let api = &core()?.api;
    let collection = ytm::playlist(api, &id, authorized(api, auth), limit.map(|n| n as usize)).await?;
    collection_json(&collection)
}

#[derive(Serialize)]
struct ReleaseDto<'a> {
    title: &'a str,
    cards: &'a [model::Card],
}

#[derive(Serialize)]
struct ArtistDto<'a> {
    id: &'a str,
    name: &'a str,
    banner: &'a [model::Thumb],
    subscribers: Option<u64>,
    monthly_audience: Option<u64>,
    subscribed: bool,
    channel_id: Option<&'a str>,
    mix: Option<&'a str>,
    description: Option<&'a str>,
    top: &'a [model::Track],
    top_playlist: Option<&'a str>,
    releases: Vec<ReleaseDto<'a>>,
    videos: &'a [model::Card],
    library: &'a [model::Card],
    playlists: &'a [model::Card],
    similar: &'a [model::Card],
}

/// An artist's page.
pub async fn artist(id: String, auth: bool) -> Result<String> {
    let api = &core()?.api;
    let page = ytm::artist(api, &id, authorized(api, auth)).await?;
    Ok(serde_json::to_string(&ArtistDto {
        id: &page.id,
        name: &page.name,
        banner: &page.banner,
        subscribers: page.subscribers,
        monthly_audience: page.monthly_audience,
        subscribed: page.subscribed,
        channel_id: page.channel_id.as_deref(),
        mix: page.mix.as_deref(),
        description: page.description.as_deref(),
        top: &page.top,
        top_playlist: page.top_playlist.as_deref(),
        releases: page.releases.iter().map(|r| ReleaseDto { title: &r.title, cards: &r.cards }).collect(),
        videos: &page.videos,
        library: &page.library,
        playlists: &page.playlists,
        similar: &page.similar,
    })?)
}

/// One song's metadata, if YouTube Music still has it.
pub async fn song(video_id: String, auth: bool) -> Result<Option<String>> {
    let api = &core()?.api;
    let track = ytm::song(api, &video_id, authorized(api, auth)).await?;
    match track {
        Some(t) => Ok(Some(serde_json::to_string(&t)?)),
        None => Ok(None),
    }
}

#[derive(Serialize)]
struct LibraryDto {
    signed_in: bool,
    name: Option<String>,
    photo: Option<String>,
    songs: Vec<model::Track>,
    playlists: Vec<model::Card>,
    albums: Vec<model::Card>,
    artists: Vec<model::Card>,
    history: Vec<model::Track>,
    uploads: Vec<model::Track>,
}

/// The signed-in account's library: saved songs, playlists, albums, artists, history and
/// uploads. Signed out, only `signed_in: false` comes back; nothing is invented.
pub async fn library() -> Result<String> {
    let api = &core()?.api;
    if api.account().is_none() {
        return Ok(serde_json::to_string(&LibraryDto {
            signed_in: false,
            name: None,
            photo: None,
            songs: Vec::new(),
            playlists: Vec::new(),
            albums: Vec::new(),
            artists: Vec::new(),
            history: Vec::new(),
            uploads: Vec::new(),
        })?);
    }
    let account = ytm::account(api).await;
    let songs = ytm::playlist(api, ytm::LIBRARY_SONGS, true, Some(500)).await;
    let (playlists, albums, artists, history, uploads) = tokio::join!(
        ytm::saved_playlists(api),
        ytm::saved_albums(api),
        ytm::subscribed_artists(api),
        ytm::history(api),
        ytm::uploads(api),
    );
    let (name, photo) = account.unwrap_or((None, None));
    let empty = |what: &str, e: anyhow::Error| {
        log::info!("library {what}: {e:#}");
    };
    let songs = songs
        .map(|c| c.tracks)
        .unwrap_or_else(|e| {
            log::info!("library songs: {e:#}");
            Vec::new()
        });
    let playlists = playlists.unwrap_or_else(|e| {
        empty("playlists", e);
        Vec::new()
    });
    let albums = albums.unwrap_or_else(|e| {
        empty("albums", e);
        Vec::new()
    });
    let artists = artists.unwrap_or_else(|e| {
        empty("artists", e);
        Vec::new()
    });
    let history = history.unwrap_or_else(|e| {
        empty("history", e);
        Vec::new()
    });
    let uploads = uploads.unwrap_or_else(|e| {
        empty("uploads", e);
        Vec::new()
    });
    Ok(serde_json::to_string(&LibraryDto {
        signed_in: true,
        name,
        photo,
        songs,
        playlists,
        albums,
        artists,
        history,
        uploads,
    })?)
}

#[derive(Serialize)]
struct StreamDto {
    url: String,
    size: u64,
    duration_ms: u64,
    loudness_db: Option<f32>,
    opus: bool,
    user_agent: String,
}

fn stream_json(stream: innertube::Stream, user_agent: &str) -> Result<String> {
    Ok(serde_json::to_string(&StreamDto {
        url: stream.url,
        size: stream.size,
        duration_ms: stream.duration_ms,
        loudness_db: stream.loudness_db,
        opus: stream.opus,
        user_agent: user_agent.to_owned(),
    })?)
}

/// Resolve an authorized playback URL for `video_id`. `aac` asks for AAC/MP4 (iOS's
/// player has no WebM Opus); otherwise the best of Opus and AAC is chosen.
///
/// The URL is time- and address-bound, as the website's own player URLs are: the player
/// resolves it again if a later request is refused.
pub async fn resolve_stream(video_id: String, aac: bool) -> Result<String> {
    let core = core()?;
    let http = crate::proxy::http();
    let want = if aac { Want::Aac } else { Want::Play };
    match visionos(&core.api, &http, &video_id, want).await {
        Ok(stream) => stream_json(stream, innertube::UA),
        Err(e) if needs_account(&e) => {
            let stream = signed_in_stream(core, &http, &video_id, want).await?;
            stream_json(stream, webmusic::UA)
        }
        Err(e) => Err(e),
    }
}

async fn visionos(api: &Api, http: &reqwest::Client, video_id: &str, want: Want) -> Result<innertube::Stream> {
    let visitor = api.visitor_data(false).await?;
    match innertube::audio_stream(http, video_id, &visitor, want).await {
        Ok(stream) => Ok(stream),
        // The account is needed, so a fresh anonymous visitor won't help.
        Err(e) if needs_account(&e) => Err(e),
        Err(e) => {
            log::info!("visionOS player: {e:#}; retrying with new visitor data");
            let visitor = api.visitor_data(true).await?;
            innertube::audio_stream(http, video_id, &visitor, want).await
        }
    }
}

async fn signed_in_stream(core: &Core, http: &reqwest::Client, video_id: &str, want: Want) -> Result<innertube::Stream> {
    let Some(session) = core.api.account() else {
        return Err(anyhow!("sign in with YouTube Music to play this song"));
    };
    match session.audio_stream(http, &core.solver, video_id, want).await {
        Ok(webmusic::Audio::YouTube(stream)) => Ok(stream),
        Ok(webmusic::Audio::Feed(_)) => Err(anyhow!("RSS podcast episodes are not supported by the mobile player yet")),
        Err(e) => Err(anyhow!("the signed-in player couldn't resolve this song: {e:#}")),
    }
}

fn needs_account(e: &anyhow::Error) -> bool {
    let message = e.to_string();
    message.contains("LOGIN_REQUIRED") || message.contains("Premium")
}

/// Prepare the JavaScript solver used by the signed-in web player. The first song of a
/// new player version otherwise waits for this.
pub async fn warm_solver() -> Result<()> {
    core()?.solver.warm(&crate::proxy::http()).await
}

#[derive(Serialize)]
struct LyricsLineDto {
    start_ms: i32,
    dur_ms: i32,
    text: String,
    instrumental: bool,
}

#[derive(Serialize)]
struct LyricsDto {
    source: String,
    synced: bool,
    lines: Vec<LyricsLineDto>,
    plain: Option<String>,
}

fn lyrics_json(source: &str, synced: bool, lines: &[lyrics::Line], plain: Option<String>) -> Result<String> {
    Ok(serde_json::to_string(&LyricsDto {
        source: source.to_owned(),
        synced,
        lines: lines
            .iter()
            .map(|l| LyricsLineDto { start_ms: l.start, dur_ms: l.dur, text: l.text.clone(), instrumental: l.instrumental })
            .collect(),
        plain,
    })?)
}

/// YouTube Music's own plain lyrics for a song.
pub async fn lyrics(video_id: String) -> Result<Option<String>> {
    let api = &core()?.api;
    ytm::lyrics(api, &video_id).await
}

/// Synced lyrics from LRCLib (the public lyrics database), falling back to LRCLib's
/// plain text and then YouTube Music's own lyrics. `duration_secs` (the track's length)
/// picks the right recording when names match several.
pub async fn synced_lyrics(
    video_id: String,
    title: String,
    artist: String,
    album: Option<String>,
    duration_secs: Option<u32>,
) -> Result<Option<String>> {
    let api = &core()?.api;
    let http = crate::proxy::http();
    let wanted = duration_secs.unwrap_or(0) as f64;
    let mut hits = lrclib(&http, &title, &artist).await.unwrap_or_else(|e| {
        log::info!("LRCLib: {e:#}");
        Vec::new()
    });
    if wanted > 0.0 {
        hits.sort_by(|a, b| (a.duration - wanted).abs().total_cmp(&(b.duration - wanted).abs()));
    }
    for hit in &hits {
        let close_enough = wanted == 0.0 || (hit.duration - wanted).abs() <= 3.0;
        if !close_enough {
            continue;
        }
        if let Some(text) = hit.synced_lyrics.as_deref().filter(|t| !t.trim().is_empty()) {
            let lines = lyrics::parse_lrc(text, (hit.duration * 1000.0) as i32);
            if !lines.is_empty() {
                return Ok(Some(lyrics_json("LRCLib", true, &lines, None)?));
            }
        }
    }
    for hit in &hits {
        let close_enough = wanted == 0.0 || (hit.duration - wanted).abs() <= 3.0;
        if !close_enough {
            continue;
        }
        if let Some(text) = hit.plain_lyrics.as_deref().filter(|t| !t.trim().is_empty()) {
            let lines = lyrics::parse_plain(text);
            if !lines.is_empty() {
                return Ok(Some(lyrics_json("LRCLib", false, &lines, Some(text.to_owned()))?));
            }
        }
    }
    if let Some(text) = ytm::lyrics(api, &video_id).await? {
        let lines = lyrics::parse_plain(&text);
        if !lines.is_empty() {
            return Ok(Some(lyrics_json("YouTube Music", false, &lines, Some(text))?));
        }
    }
    let _ = album;
    Ok(None)
}

#[derive(serde::Deserialize)]
#[serde(rename_all = "camelCase")]
// Names come back from LRCLib and are kept so the payload stays documented;
// matching currently uses duration and the lyric fields only.
#[allow(dead_code)]
struct LrclibHit {
    #[serde(default)]
    track_name: String,
    #[serde(default)]
    artist_name: String,
    #[serde(default)]
    duration: f64,
    #[serde(default)]
    synced_lyrics: Option<String>,
    #[serde(default)]
    plain_lyrics: Option<String>,
}

async fn lrclib(http: &reqwest::Client, title: &str, artist: &str) -> Result<Vec<LrclibHit>> {
    let hits: Vec<LrclibHit> = http
        .get("https://lrclib.net/api/search")
        .query(&[("track_name", title), ("artist_name", artist)])
        .header(reqwest::header::USER_AGENT, concat!("ytm-rs/", env!("CARGO_PKG_VERSION"), " (https://github.com/grapedjuice/ytm-rs)"))
        .timeout(std::time::Duration::from_secs(10))
        .send()
        .await?
        .error_for_status()?
        .json()
        .await?;
    Ok(hits)
}

/// Songs related to `video_id` for an endless queue.
pub async fn radio(video_id: String, mix: Option<String>, auth: bool, limit: u32) -> Result<String> {
    let api = &core()?.api;
    let tracks = ytm::radio(api, &video_id, mix.as_deref(), authorized(api, auth), limit as usize).await?;
    Ok(serde_json::to_string(&tracks)?)
}

/// Like or unlike a song.
pub async fn set_like(video_id: String, like: bool) -> Result<()> {
    core()?.api.account().ok_or_else(|| anyhow!("sign in to like songs"))?;
    ytm::set_like(&core()?.api, &video_id, like).await?;
    Ok(())
}

/// Save a song to the library or remove it.
pub async fn save_song(video_id: String, save: bool) -> Result<()> {
    core()?.api.account().ok_or_else(|| anyhow!("sign in to save songs"))?;
    ytm::save_song(&core()?.api, &video_id, save).await?;
    Ok(())
}

/// Save an album (its playlist id) to the library or remove it.
pub async fn save_collection(playlist_id: String, save: bool) -> Result<()> {
    core()?.api.account().ok_or_else(|| anyhow!("sign in to save albums"))?;
    ytm::save_collection(&core()?.api, &playlist_id, save).await?;
    Ok(())
}

/// Subscribe to an artist's channel or unsubscribe.
pub async fn set_subscribed(channel_id: String, on: bool) -> Result<()> {
    core()?.api.account().ok_or_else(|| anyhow!("sign in to follow artists"))?;
    ytm::set_subscribed(&core()?.api, &channel_id, on).await?;
    Ok(())
}

/// Create a playlist, optionally with one song in it; returns its id.
pub async fn create_playlist(title: String, video_id: Option<String>) -> Result<String> {
    core()?.api.account().ok_or_else(|| anyhow!("sign in to create playlists"))?;
    ytm::create_playlist(&core()?.api, &title, video_id.as_deref()).await
}

/// Add songs to a playlist. With `skip_duplicates`, songs it already has are left out;
/// otherwise `false` comes back when it has some of them and nothing was added.
pub async fn add_to_playlist(playlist_id: String, video_ids: Vec<String>, skip_duplicates: bool) -> Result<bool> {
    core()?.api.account().ok_or_else(|| anyhow!("sign in to edit playlists"))?;
    let duplicates = if skip_duplicates { ytm::Duplicates::Skip } else { ytm::Duplicates::Ask };
    ytm::add_videos(&core()?.api, &playlist_id, &video_ids, duplicates).await
}

/// Delete one of the account's playlists.
pub async fn delete_playlist(playlist_id: String) -> Result<()> {
    core()?.api.account().ok_or_else(|| anyhow!("sign in to edit playlists"))?;
    ytm::delete_playlist(&core()?.api, &playlist_id).await?;
    Ok(())
}

/// The `Track` JSON of the current song, clock information included, for the queue.
pub async fn playlist_more(token: String, auth: bool) -> Result<String> {
    let api = &core()?.api;
    let (tracks, set_ids, next) = ytm::playlist_more(api, &token, authorized(api, auth)).await?;
    Ok(serde_json::to_string(&json!({ "tracks": tracks, "set_ids": set_ids, "continuation": next }))?)
}

#[cfg(feature = "test-support")]
pub mod test_support {
    //! Pure mapping entry points for the crate's integration tests. Not built into the
    //! app: `cargo test --features test-support` compiles this module.

    use super::*;

    /// A playlist-shaped collection mapped the way a page's response is.
    pub fn sample_collection_json() -> Result<String> {
        let collection = crate::backend::Collection {
            id: "VLPLtest".into(),
            is_album: false,
            save_id: Some("OLAK5uy_test".into()),
            mix: Some("RDAMVMtest".into()),
            title: "Road trip".into(),
            subtitle: "You".into(),
            artists: vec![model::Link { name: "You".into(), id: None }],
            description: Some("Songs for the road".into()),
            thumbs: vec![model::Thumb { url: "https://example.test/a".into(), width: 120, height: 120 }],
            tracks: vec![sample_track()],
            set_ids: vec![Some("set-1".into())],
            count: Some(2),
            owned: true,
            sorts: vec![crate::backend::PlaylistSort {
                name: "Manual order".into(),
                on: true,
                manual: true,
                actions: serde_json::json!([]),
            }],
        };
        collection_json(&collection)
    }

    fn sample_track() -> model::Track {
        model::Track {
            id: "video-1".into(),
            title: "A song".into(),
            artists: vec![model::Link { name: "An artist".into(), id: Some("UCartist".into()) }],
            album: Some(model::Link { name: "An album".into(), id: None }),
            duration: Some(213),
            thumbs: Vec::new(),
            track_nr: Some(1),
            plays: Some(1_000),
            music_video: false,
            video: false,
            explicit: false,
            stands_for: None,
        }
    }

    /// Plain or LRC lyrics parsed and mapped like [`synced_lyrics`] maps a provider's.
    pub fn lyrics_json_from_lrc(source: &str, lrc: &str, song_ms: i32) -> Result<String> {
        let lines = lyrics::parse_lrc(lrc, song_ms);
        lyrics_json(source, true, &lines, None)
    }

    /// The section name [`search`] maps `name` to, for the filter table test.
    pub fn search_filter_name(name: &str) -> &'static str {
        match search_filter(name) {
            ytm::Filter::Songs => "Songs",
            ytm::Filter::Videos => "Videos",
            ytm::Filter::Albums => "Albums",
            ytm::Filter::Artists => "Artists",
            ytm::Filter::Playlists => "Playlists",
            ytm::Filter::Community => "Community",
            ytm::Filter::Podcasts => "Podcasts",
            ytm::Filter::Episodes => "Episodes",
        }
    }
}

